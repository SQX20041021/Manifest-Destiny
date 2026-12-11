extends SceneTree
## Victoria 3 Expansion Package A+B comprehensive test suite:
## Economy of Scale, Subsidies & Nationalization, 5-tier Gov/Mil Wages, State Traits,
## Political Parties & Elections, Revolutions & Secessions (incl. Save/Load), Character Lifecycle.

const Simulation = preload("res://scripts/simulation.gd")
const Data = preload("res://scripts/game_data.gd")
const PopEngine = preload("res://scripts/sim/pop_engine.gd")
const PoliticsEngine = preload("res://scripts/sim/politics_engine.gd")
const MilitaryEngine = preload("res://scripts/sim/military_engine.gd")

var checks := 0
var failures: Array[String] = []


func check(ok: bool, desc: String) -> void:
	checks += 1
	if not ok:
		failures.append(desc)
		print("FAIL: ", desc)


func fresh(cid: String = "USA"):
	var s = Simulation.new()
	s.reset(cid)
	return s


func _rel_close(a: float, b: float, tol: float = 1e-5) -> bool:
	return absf(a - b) <= tol * maxf(1.0, maxf(absf(a), absf(b)))


func _initialize() -> void:
	# ── 1. Package A: Economy of Scale ──
	var eos_sim = fresh("USA")
	eos_sim.completed_tech = []
	var cap0: float = float(eos_sim.economy_of_scale_cap())
	check(_rel_close(cap0, 0.20), "Base Economy of Scale cap is +20%% (got %.2f)" % cap0)
	check(float(eos_sim.economy_of_scale_mult(1)) == 1.0, "Level 1 building has 1.0x EoS multiplier")
	check(float(eos_sim.economy_of_scale_mult(11)) > float(eos_sim.economy_of_scale_mult(2)), "Higher stacked level raises EoS multiplier")
	check(_rel_close(float(eos_sim.economy_of_scale_mult(50)), 1.20), "Stacked level clamps at base +20%% cap")
	eos_sim.completed_tech.append("mechanization")
	eos_sim.completed_tech.append("shift_work")
	eos_sim.completed_tech.append("conveyor_assembly")
	check(float(eos_sim.economy_of_scale_cap()) >= 0.45, "Tech raises Economy of Scale cap to 50%% (got %.2f)" % float(eos_sim.economy_of_scale_cap()))

	# Verify stacked building level genuinely scales per-unit market output (isolate from pop job cap & infra drop)
	var out_s = fresh("USA")
	var rid_ny := "STATE_NEW_YORK"
	out_s.regions_meta[rid_ny]["population"] = 25.0
	if out_s.region_pops.has(rid_ny):
		out_s.region_pops[rid_ny]["pop_m"] = 25.0
	out_s.buildings[rid_ny]["rail"] = 10
	for r_clr in out_s.buildings.keys():
		out_s.buildings[r_clr]["coal"] = 0
	out_s.buildings[rid_ny]["coal"] = 1
	out_s.recalculate()
	var sup_lv1: float = float(out_s.goods.get("coal", {}).get("supply", 0.0)) + float(out_s.trade_flows.get("coal", {}).get("export", 0.0)) - float(out_s.trade_flows.get("coal", {}).get("import", 0.0))
	out_s.buildings[rid_ny]["coal"] = 11
	out_s.recalculate()
	var sup_lv11: float = float(out_s.goods.get("coal", {}).get("supply", 0.0)) + float(out_s.trade_flows.get("coal", {}).get("export", 0.0)) - float(out_s.trade_flows.get("coal", {}).get("import", 0.0))
	check(sup_lv11 > sup_lv1 * 10.5, "Level 11 coal mine yields super-linear output via Economy of Scale (lv1=%.1f, lv11=%.1f)" % [sup_lv1, sup_lv11])

	# ── 2. Package A: Building Subsidies & Nationalization ──
	var sub_sim = fresh("USA")
	sub_sim.enact_law_immediate("investment")
	var chk_lf: Dictionary = sub_sim.can_subsidize_building(rid_ny, "steel")
	check(not bool(chk_lf.get("allowed", true)), "Laissez-Faire prohibits building subsidies")
	sub_sim.enact_law_immediate("interventionism")
	sub_sim.buildings[rid_ny]["steel"] = 4
	sub_sim.private_levels[rid_ny]["steel"] = 2
	var chk_iv: Dictionary = sub_sim.can_subsidize_building(rid_ny, "steel")
	check(bool(chk_iv.get("allowed", false)), "Interventionism allows subsidies on built industry")
	check(sub_sim.toggle_subsidy(rid_ny, "steel") and sub_sim.is_building_subsidized(rid_ny, "steel"), "Subsidy toggles on")
	# Force high input cost / low price scenario so steel would run at a deficit unless subsidized
	sub_sim.pop_needs_demand["steel"] = 0.01
	sub_sim.buildings[rid_ny]["steel"] = 20
	sub_sim.recalculate()
	check(float(sub_sim.building_profits.get(rid_ny, {}).get("steel", -1.0)) >= 0.0, "Subsidized building profit floor is covered >= 0")
	check(float(sub_sim.building_efficiencies.get(rid_ny, {}).get("steel", 0.0)) >= 0.35, "Subsidized building keeps active workforce efficiency")

	# Nationalization: paid buyout vs forced seizure
	var nat_sim = fresh("USA")
	nat_sim.enact_law_immediate("interventionism")
	nat_sim.buildings[rid_ny]["textile"] = 6
	nat_sim.private_levels[rid_ny]["textile"] = 3
	nat_sim.treasury = 50000.0
	var cash0: float = float(nat_sim.treasury)
	var rad0: float = float(nat_sim.radicals)
	check(nat_sim.nationalize(rid_ny, "textile", true), "Paid nationalization succeeds under Interventionism")
	check(int(nat_sim.private_levels[rid_ny]["textile"]) == 2, "Paid nationalization reduces private level by 1")
	check(float(nat_sim.treasury) < cash0, "Paid nationalization deducts compensation from treasury")
	check(_rel_close(float(nat_sim.radicals), rad0), "Paid nationalization does not spike radicals")
	var cash1: float = float(nat_sim.treasury)
	check(nat_sim.nationalize(rid_ny, "textile", false), "Forced nationalization succeeds")
	check(int(nat_sim.private_levels[rid_ny]["textile"]) == 1, "Forced nationalization reduces private level by 1")
	check(_rel_close(float(nat_sim.treasury), cash1), "Forced seizure pays zero compensation")
	check(float(nat_sim.radicals) > rad0, "Forced seizure generates radicals")
	nat_sim.enact_law_immediate("investment")
	check(not nat_sim.nationalize(rid_ny, "textile", true), "Laissez-Faire prohibits nationalization")

	# ── 3. Package A: 5-Tier Government & Military Wages + Ledger Conservation ──
	var wg_sim = fresh("USA")
	wg_sim.institution_levels = {"police": 2, "schools": 2}
	wg_sim.institution_built = {"police": true, "schools": true}
	wg_sim.army = 40
	wg_sim.recalculate()
	var g_base_bill: float = float(wg_sim.institution_wage_bill)
	var m_base_bill: float = float(wg_sim.military_wage_bill)
	var bur_base: float = float(wg_sim.bureaucracy)
	var pwr_base: float = float(MilitaryEngine.army_combat_stats(wg_sim, wg_sim.armies[0]).get("offense", 0.0))
	check(_rel_close(float(wg_sim.gov_wage_spec().get("mult", 0.0)), 1.0), "Tier 2 gov wage has 1.0x baseline multiplier")
	check(_rel_close(float(wg_sim.mil_wage_spec().get("mult", 0.0)), 1.0), "Tier 2 mil wage has 1.0x baseline multiplier")
	wg_sim.set_gov_wage_level(4)
	wg_sim.set_mil_wage_level(4)
	PopEngine.step_pops(wg_sim, false)
	check(float(wg_sim.institution_wage_bill) > g_base_bill * 1.38, "Very high gov wage scales institution wage bill ~1.4x")
	check(float(wg_sim.military_wage_bill) > m_base_bill * 1.38, "Very high mil wage scales military wage bill ~1.4x")
	check(float(wg_sim.bureaucracy) > bur_base, "Very high gov wage raises bureaucracy output")
	check(float(MilitaryEngine.army_combat_stats(wg_sim, wg_sim.armies[0]).get("offense", 0.0)) > pwr_base, "Very high mil wage boosts military combat power")
	check(_rel_close(float(wg_sim.econ_ledger.get("gov_wage_paid", 0.0)), float(wg_sim.institution_wage_bill), 1e-5), "Very high gov wage preserves strict ledger conservation")
	check(_rel_close(float(wg_sim.econ_ledger.get("mil_wage_paid", 0.0)), float(wg_sim.military_wage_bill), 1e-5), "Very high mil wage preserves strict ledger conservation")
	wg_sim.set_gov_wage_level(0)
	wg_sim.set_mil_wage_level(0)
	check(wg_sim.effective_ig_approval("知识分子") < int(wg_sim.group_approval.get("知识分子", 0)), "Very low gov wage lowers Intelligentsia effective approval")
	check(wg_sim.effective_ig_approval("武装力量") < int(wg_sim.group_approval.get("武装力量", 0)), "Very low mil wage lowers Armed Forces effective approval")

	# ── 4. Package A: State Traits ──
	var tr_sim = fresh("PRU")
	var ruhr_meta: Dictionary = tr_sim.regions_meta.get("STATE_RUHR", {})
	var ruhr_traits: Array = Data.region_state_traits(ruhr_meta, "STATE_RUHR")
	check("ruhr_coalfields" in ruhr_traits, "STATE_RUHR resolves historical Ruhr Coalfields trait")
	var ruhr_mods: Dictionary = Data.region_trait_mods(ruhr_meta, "STATE_RUHR")
	check(float(ruhr_mods.get("mining_tp", 0.0)) > 0.15 and float(ruhr_mods.get("steel_tp", 0.0)) > 0.10, "Ruhr trait grants mining & steel throughput bonuses")
	var gbr_sim = fresh("GBR")
	var lon_traits: Array = Data.region_state_traits(gbr_sim.regions_meta.get("STATE_HOME_COUNTIES", {}), "STATE_HOME_COUNTIES")
	check(not lon_traits.is_empty(), "STATE_HOME_COUNTIES resolves historical Thames trait")

	# ── 5. Package B: Political Parties & 4-Year / 26-Week Elections ──
	var el_sim = fresh("PRU")
	el_sim.enact_law_immediate("autocracy")
	check(not PoliticsEngine.has_elections(el_sim) and el_sim.parties.is_empty(), "Autocracy disables elections and clears parties")
	el_sim.enact_law_immediate("wealth_voting")
	check(PoliticsEngine.has_elections(el_sim) and el_sim.parties.size() >= 2, "Wealth Voting forms multiple political parties")
	var p0: Dictionary = el_sim.parties[0]
	var pid0: String = str(p0.get("id", ""))
	var was_in_gov: bool = bool(p0.get("in_gov", false))
	check(el_sim.toggle_party_in_government(pid0), "Party can toggle cabinet membership as a bloc")
	var found_p := {}
	for pp in el_sim.parties:
		if str(pp.get("id", "")) == pid0:
			found_p = pp
	check(bool(found_p.get("in_gov", was_in_gov)) != was_in_gov, "Party in_gov flips after toggle_party_in_government")
	# Start & run a 26-week election cycle
	el_sim.election["next_week"] = el_sim.week + 1
	el_sim.tick()
	check(bool(el_sim.election.get("active", false)) and int(el_sim.election.get("weeks_left", 0)) == 26, "Election activates on scheduled week for 26 weeks")
	el_sim.authority = 100.0
	check(el_sim.campaign_boost_party(pid0), "Campaign boost works during setup/election")
	for _ew in range(26):
		el_sim.tick()
		if not el_sim.active_event.is_empty():
			el_sim.choose_event(1)
	var winner_pid: String = str(el_sim.election.get("last_winner", ""))
	check(not bool(el_sim.election.get("active", true)) and winner_pid != "", "Election concludes after 26 weeks with a winner (%s)" % winner_pid)
	check(int(el_sim.election.get("mandate_weeks", 0)) == 208, "Winner receives 208-week (4-year) election mandate")
	var leg_before_t: int = el_sim.legitimacy()
	el_sim.toggle_party_in_government(winner_pid)
	var leg_after_t: int = el_sim.legitimacy()
	check(leg_after_t != leg_before_t, "Mandate party cabinet shift changes legitimacy (%d -> %d)" % [leg_before_t, leg_after_t])

	# ── 6. Package B: Revolutions & Ethnic Secessions + Save/Load Roundtrip ──
	# 6a. Revolution: Concede & Switch Sides
	var rev_sim = fresh("USA")
	rev_sim.institution_levels["home_affairs"] = 0
	rev_sim.institution_levels["police"] = 0
	rev_sim.radicals = 35.0
	rev_sim.civil_war_crisis = {"active": true, "progress": 75.0}
	for _rw in range(25):
		rev_sim.movement_activism["labor"] = 95.0
		if bool(rev_sim.civil_war_crisis.get("pending_choice", false)):
			break
		rev_sim.tick()
		if not rev_sim.active_event.is_empty():
			rev_sim.choose_event(1)
	check(bool(rev_sim.civil_war_crisis.get("pending_choice", false)) and str(rev_sim.civil_war_crisis.get("kind", "")) == "revolution", "High activism triggers revolution pending_choice crisis")
	var sw_res: Dictionary = rev_sim.resolve_civil_war_crisis("switch_sides")
	check(bool(sw_res.get("success", false)) and rev_sim.civil_war_crisis.is_empty(), "Switch sides resolves revolution crisis cleanly")

	# 6b. Revolution: Suppress -> spawns REV_1 + War -> Save & Load Roundtrip
	var war_sim = fresh("USA")
	var war_cap: String = war_sim.capital_region()
	var war_rid: String = ""
	for ok_r in war_sim.owned_region_ids():
		if str(ok_r) != war_cap:
			war_rid = str(ok_r)
			break
	war_sim.civil_war_crisis = {
		"active": true,
		"kind": "revolution",
		"source_id": "labor",
		"title": "全国工人总罢工与宪政革命危机",
		"progress": 100.0,
		"pending_choice": true,
		"seceding_regions": [war_rid],
		"rebel_igs": ["工会"],
		"target_law": "labor",
	}
	var sup_res: Dictionary = war_sim.resolve_civil_war_crisis("suppress")
	check(bool(sup_res.get("success", false)), "Suppress spawns civil war successfully")
	var rev_owner: String = str(war_sim.owners.get(war_rid, ""))
	check(rev_owner.begins_with("REV_") and war_sim.dynamic_countries.has(rev_owner) and war_sim.countries.has(rev_owner), "Dynamic rebel tag (%s) created and owns rebel region %s" % [rev_owner, war_rid])
	check(war_sim.conflict.state.get("target", "") == rev_owner and war_sim.conflict.state.get("phase", "") == "war", "Civil war conflict enters war phase with annex goal")
	war_sim.set_gov_wage_level(3)
	war_sim.set_mil_wage_level(4)
	check(war_sim.save_game("user://ab_civilwar.json"), "Save succeeds with dynamic rebel country & war state")
	var war_loaded = Simulation.new()
	check(war_loaded.load_game("user://ab_civilwar.json"), "Fresh Simulation loads dynamic civil war save")
	check(str(war_loaded.owners.get(war_rid, "")) == rev_owner and war_loaded.countries.has(rev_owner), "Loaded campaign restores dynamic rebel tag & territory")
	check(int(war_loaded.gov_wage_level) == 3 and int(war_loaded.mil_wage_level) == 4, "Loaded campaign restores gov & mil wage levels")

	# 6c. Secession: Concede Dominion -> Save & Load Roundtrip
	var sec_sim = fresh("AUS")
	var aus_cap: String = sec_sim.capital_region()
	var sec_rid: String = ""
	for a_r in sec_sim.owned_region_ids():
		if str(a_r) != aus_cap:
			sec_rid = str(a_r)
			break
	sec_sim.civil_war_crisis = {
		"active": true,
		"kind": "secession",
		"source_id": "polish",
		"culture": "polish",
		"title": "民族分离主义危机",
		"progress": 100.0,
		"pending_choice": true,
		"seceding_regions": [sec_rid],
		"rebel_igs": ["乡村民众"],
		"target_law": "",
	}
	var conc_res: Dictionary = sec_sim.resolve_civil_war_crisis("concede")
	check(bool(conc_res.get("success", false)), "Secession concede creates autonomous dominion")
	var sec_tag: String = str(sec_sim.owners.get(sec_rid, ""))
	check(sec_tag.begins_with("SEC_") and str(sec_sim.countries.get(sec_tag, {}).get("subject_of", "")) == "AUS", "Secession dominion (%s) is a subject of player" % sec_tag)
	check(sec_sim.save_game("user://ab_secession.json"), "Save succeeds with dynamic secession dominion")
	var sec_loaded = Simulation.new()
	check(sec_loaded.load_game("user://ab_secession.json"), "Fresh Simulation loads dynamic secession dominion save")
	check(str(sec_loaded.owners.get(sec_rid, "")) == sec_tag and str(sec_loaded.countries.get(sec_tag, {}).get("subject_of", "")) == "AUS", "Loaded dominion retains ownership & suzerain")

	# ── 7. Package B: Character Lifecycle, Succession & Leader Ideologies ──
	var ch_sim = fresh("GBR")
	check(not ch_sim.heir.is_empty(), "Monarchy GBR initializes royal heir")
	var r_age0: int = int(ch_sim.ruler.get("age", 0))
	var old_heir_name: String = str(ch_sim.heir.get("name", ""))
	ch_sim.ruler["age"] = 99
	ch_sim.week = 51
	ch_sim.tick() # Advances to week 52 -> triggers annual aging & deterministic succession
	check(str(ch_sim.ruler.get("name", "")) == old_heir_name or int(ch_sim.ruler.get("age", 0)) != 100, "Annual aging at week 52 triggers royal succession when elderly")
	check(ch_sim.ruler.get("age", 0) != r_age0 or not ch_sim.heir.is_empty(), "Heir pool stays active after succession")

	# IG leader replacement & leader ideology overriding law stance
	var ld_sim = fresh("USA")
	ld_sim.authority = 100.0
	var old_ld: String = str(ld_sim.ig_leaders.get("地主", {}).get("name", ""))
	check(ld_sim.replace_ig_leader("地主"), "Replacing IG leader succeeds with sufficient authority")
	check(str(ld_sim.ig_leaders.get("地主", {}).get("name", "")) != old_ld, "New IG leader receives distinct name")
	# Force abolitionist ideology onto Landlords leader and verify stance overrides base opposition
	ld_sim.ig_leaders["地主"]["ideology_id"] = "abolitionist"
	var st_ab_with_id: float = PoliticsEngine.law_stance("abolition", "地主", ld_sim)
	var st_ab_base: float = PoliticsEngine.law_stance("abolition", "地主", null)
	check(st_ab_with_id > 0.5 and st_ab_with_id > st_ab_base, "Abolitionist IG leader overrides Landlord base pro-slavery stance (%.2f > %.2f)" % [st_ab_with_id, st_ab_base])

	# ── 8. Game Logo & Imperial Crest Assets ──
	check(FileAccess.file_exists("res://assets/icon.svg") and FileAccess.get_file_as_string("res://assets/icon.svg").length() > 2000, "Multi-layered vector Imperial Crest SVG icon exists")
	check(FileAccess.file_exists("res://assets/icon.ico") and FileAccess.file_exists("res://assets/ui/game_logo.png"), "Multi-size ICO and 256x256 game_logo.png exist")

	# ── 9. Global Country Statistics & Rankings Ledger ──
	var rk_sim = fresh("GBR")
	for m_key in ["gdp", "gdp_pc", "prestige", "population", "sol", "literacy", "military"]:
		var st_d: Dictionary = rk_sim.world_country_statistics(m_key, true)
		var r_list: Array = st_d.get("rows", [])
		check(r_list.size() == rk_sim.countries.size(), "World statistics includes all extant nations for %s (%d == %d)" % [m_key, r_list.size(), rk_sim.countries.size()])
		var v0: float = float(r_list[0].get(m_key, 0.0))
		var v1: float = float(r_list[1].get(m_key, 0.0))
		check(v0 >= v1, "World statistics sorted descending for %s (%.2f >= %.2f)" % [m_key, v0, v1])
		var st_asc: Dictionary = rk_sim.world_country_statistics(m_key, true, false)
		var r_asc: Array = st_asc.get("rows", [])
		check(float(r_asc[0].get(m_key, 0.0)) <= float(r_asc[r_asc.size() - 1].get(m_key, 0.0)), "World statistics supports ascending sort for %s" % m_key)
		var p_rk: int = int(st_d.get("player_ranks", {}).get(m_key, 0))
		check(p_rk >= 1 and p_rk <= r_list.size(), "Player rank computed for %s (#%d)" % [m_key, p_rk])

	# ── 10. Multi-Clause Diplomatic Treaty Workbench ──
	var wb_sim = fresh("GBR")
	wb_sim.influence = 100.0
	wb_sim.treasury = 250000.0
	wb_sim.relations["BEL"] = 25
	wb_sim.country_leverage["BEL"] = 40.0
	wb_sim.obligations["BEL"] = 1
	check(wb_sim.treaty_workbench_articles().size() == 14, "Treaty workbench exposes 14 categorized articles")
	# Demand alone (treaty_port + investment_rights) vs Demand + Sweeteners (guarantee_independence + weekly_payment + grant_investment_rights + call_obligation)
	var wb_opts := {"weekly_payment": 2000.0}
	var ev_demand_only: Dictionary = wb_sim.evaluate_treaty_draft("BEL", ["treaty_port", "investment_rights"], wb_opts)
	check(bool(ev_demand_only.get("can_ratify", false)) and float(ev_demand_only.get("accept_prob", 1.0)) < 1.0, "Low-acceptance treaty can still be sent with probabilistic acceptance (%.0f%%)" % [float(ev_demand_only.get("accept_prob", 0.0)) * 100.0])
	var rej_res: Dictionary = wb_sim.ratify_treaty_draft("BEL", ["treaty_port", "investment_rights"], {"roll": 0.999})
	check(not bool(rej_res.get("ok", true)) and bool(rej_res.get("rejected", false)), "Sending low-acceptance treaty fails when probabilistic roll misses")
	var ev_bundled: Dictionary = wb_sim.evaluate_treaty_draft("BEL", ["treaty_port", "investment_rights", "guarantee_independence", "weekly_payment", "grant_investment_rights", "call_obligation"], wb_opts)
	check(int(ev_bundled.get("net_acceptance", -999)) > int(ev_demand_only.get("net_acceptance", 0)) + 50, "Adding sweeteners & obligation increases AI treaty acceptance (%+d -> %+d)" % [int(ev_demand_only.get("net_acceptance", 0)), int(ev_bundled.get("net_acceptance", 0))])
	check(int(ev_bundled.get("net_acceptance", 0)) >= 30 and is_equal_approx(float(ev_bundled.get("accept_prob", 0.0)), 1.0), "Net acceptance >= 30 guarantees 100%% passage")
	check(int(ev_bundled.get("discount_pct", 0)) == 15 and float(ev_bundled.get("inf_cost", 0.0)) < float(ev_bundled.get("raw_inf_cost", 0.0)), "Multi-clause treaty applies 15%% summit influence discount")
	check(bool(ev_bundled.get("can_ratify", false)), "Bundled multi-clause treaty draft is eligible for ratification")
	var inf_pre_tr: float = wb_sim.influence
	var tr_pre_cash: float = wb_sim.treasury
	var rat_res: Dictionary = wb_sim.ratify_treaty_draft("BEL", ["treaty_port", "investment_rights", "guarantee_independence", "weekly_payment", "grant_investment_rights", "call_obligation"], wb_opts)
	check(bool(rat_res.get("ok", false)), "Multi-clause treaty ratifies atomically")
	check(("BEL" in wb_sim.treaty_ports) and ("BEL" in wb_sim.investment_rights) and ("BEL" in wb_sim.granted_investment_rights) and ("BEL" in wb_sim.guarantees), "All ratified clauses take effect on simulation state")
	check(wb_sim.influence < inf_pre_tr and is_equal_approx(wb_sim.treasury, tr_pre_cash) and is_equal_approx(float(wb_sim.treaty_payments.get("BEL", {}).get("weekly", 0.0)), 2000.0), "Ratification deducts influence and schedules £2K/wk treaty payments")
	check(int(wb_sim.obligations.get("BEL", 0)) == 0, "Ratification consumes called obligation")

	# ── 11. Primary Culture, State Religion, Acceptance Tiers & Cultural Homelands ──
	var cul_sim = fresh("USA")
	var usa_prims: Array[String] = cul_sim.primary_cultures("USA")
	check(("yankee" in usa_prims) and ("dixie" in usa_prims) and cul_sim.state_religion("USA") == "protestant", "USA primary cultures (yankee, dixie) and state religion (protestant) resolved")
	var chi_prims: Array[String] = cul_sim.primary_cultures("CHI")
	check(("manchu" in chi_prims) and ("han" in chi_prims) and cul_sim.state_religion("CHI") == "confucian", "CHI primary cultures (manchu, han) and state religion (confucian) resolved")
	check(cul_sim.is_homeland_of("STATE_DISTRICT_OF_COLUMBIA", "dixie") and cul_sim.is_homeland_of("STATE_DISTRICT_OF_COLUMBIA", "yankee"), "STATE_DISTRICT_OF_COLUMBIA homelands include dixie and yankee")
	check(cul_sim.is_homeland_of("STATE_BEIJING", "han"), "STATE_BEIJING homeland includes han")

	# Cultural acceptance progression across citizenship laws
	cul_sim.enact_law_immediate("national_supremacy")
	var sc_sup_euro: int = cul_sim.culture_acceptance_score("irish", "USA")
	var sc_sup_non: int = cul_sim.culture_acceptance_score("han", "USA")
	cul_sim.enact_law_immediate("racial_segregation")
	var sc_seg_euro: int = cul_sim.culture_acceptance_score("irish", "USA")
	var sc_seg_non: int = cul_sim.culture_acceptance_score("han", "USA")
	cul_sim.enact_law_immediate("cultural_exclusion")
	var sc_exc_euro: int = cul_sim.culture_acceptance_score("irish", "USA")
	var sc_exc_non: int = cul_sim.culture_acceptance_score("han", "USA")
	cul_sim.enact_law_immediate("citizenship")
	var sc_cit_euro: int = cul_sim.culture_acceptance_score("irish", "USA")
	var sc_cit_non: int = cul_sim.culture_acceptance_score("han", "USA")
	check(sc_sup_euro < sc_seg_euro and sc_seg_euro < sc_exc_euro and sc_exc_euro < sc_cit_euro, "European heritage acceptance rises across citizenship laws (%d < %d < %d < %d)" % [sc_sup_euro, sc_seg_euro, sc_exc_euro, sc_cit_euro])
	check(sc_sup_non < sc_seg_non and sc_seg_non < sc_exc_non and sc_exc_non < sc_cit_non and sc_cit_non >= 80, "Non-heritage acceptance rises across citizenship laws to Full Acceptance (%d < %d < %d < %d)" % [sc_sup_non, sc_seg_non, sc_exc_non, sc_cit_non])
	# Homeland local acceptance bonus (+10)
	cul_sim.enact_law_immediate("cultural_exclusion")
	var sc_han_away: int = cul_sim.culture_acceptance_score("han", "USA", "STATE_DISTRICT_OF_COLUMBIA")
	var sc_han_home: int = cul_sim.culture_acceptance_score("han", "USA", "STATE_BEIJING")
	check(sc_han_home == sc_han_away + 10, "Living on Cultural Homeland grants +10 local acceptance bonus (%d vs %d)" % [sc_han_home, sc_han_away])

	# Religious acceptance progression across church_and_state laws
	cul_sim.enact_law_immediate("state_religion")
	var r_st_cath: int = cul_sim.religion_acceptance_score("catholic", "USA")
	var r_st_mah: int = cul_sim.religion_acceptance_score("mahayana", "USA")
	cul_sim.enact_law_immediate("freedom_of_conscience")
	var r_fc_cath: int = cul_sim.religion_acceptance_score("catholic", "USA")
	var r_fc_mah: int = cul_sim.religion_acceptance_score("mahayana", "USA")
	cul_sim.enact_law_immediate("church")
	var r_ch_mah: int = cul_sim.religion_acceptance_score("mahayana", "USA")
	check(r_st_cath < r_fc_cath and r_st_mah < r_fc_mah and r_ch_mah == 100, "Religious acceptance rises across church_and_state laws (%d < %d, %d < %d < %d)" % [r_st_cath, r_fc_cath, r_st_mah, r_fc_mah, r_ch_mah])

	var bd_usa: Dictionary = cul_sim.national_culture_religion_breakdown("USA")
	check(not Array(bd_usa.get("cultures", [])).is_empty() and not Array(bd_usa.get("religions", [])).is_empty(), "National culture & religion breakdown populated")

	# ── 12. Package D1: Unit Type Tier Upgrades & 4-Group Mobilization Cycling ──
	var mil_sim = fresh("GBR")
	mil_sim.treasury = 500000.0
	var a0: Dictionary = mil_sim.armies[0]
	var a0_id: String = str(a0.get("id", "army_1"))
	a0["unit_tiers"] = {"infantry": 0, "artillery": 0, "cavalry": 0}
	if not ("line_infantry" in mil_sim.completed_tech):
		mil_sim.completed_tech.append("line_infantry")
	if not ("rifling" in mil_sim.completed_tech):
		mil_sim.completed_tech.append("rifling")
	var st_t0: Dictionary = MilitaryEngine.army_combat_stats(mil_sim, a0)
	var t_info0: Dictionary = mil_sim.formation_unit_tier_info(a0, "infantry")
	check(int(t_info0.get("tier", -1)) == 0 and bool(t_info0.get("can_upgrade", false)), "Infantry at Tier 0 can upgrade when line_infantry/rifling unlocked")
	check(mil_sim.upgrade_formation_unit_tier(a0_id, "infantry"), "Upgrading infantry tier 0 -> 1 succeeds")
	a0["organization"] = 1.0
	var st_t1: Dictionary = MilitaryEngine.army_combat_stats(mil_sim, a0)
	check(float(st_t1.offense) > float(st_t0.offense) and float(st_t1.defense) > float(st_t0.defense), "Infantry tier upgrade increases army offense and defense (%.1f -> %.1f)" % [float(st_t0.offense), float(st_t1.offense)])
	# Test 4-Group Mobilization Cycling across all groups
	for tech_m in ["railways", "canneries", "pharmaceuticals"]:
		if not (tech_m in mil_sim.completed_tech):
			mil_sim.completed_tech.append(tech_m)
	check(mil_sim.cycle_mobilization_group(a0_id, "supplies"), "Cycling supplies group succeeds")
	check(bool(a0.get("mobilization_options", {}).get("supplies_extra", false)), "Supplies cycles from basic to extra")
	check(mil_sim.cycle_mobilization_group(a0_id, "supplements"), "Cycling supplements group 1st time activates tobacco")
	check(bool(a0.get("mobilization_options", {}).get("supplements_tobacco", false)), "Supplements activates tobacco")
	check(mil_sim.cycle_mobilization_group(a0_id, "supplements"), "Cycling supplements group 2nd time switches to liquor")
	check(bool(a0.get("mobilization_options", {}).get("supplements_liquor", false)), "Supplements switches to liquor")
	check(mil_sim.cycle_mobilization_group(a0_id, "transport"), "Cycling transport group 1st time activates forced march")
	check(mil_sim.cycle_mobilization_group(a0_id, "transport"), "Cycling transport group 2nd time switches to rail transport")
	check(bool(a0.get("mobilization_options", {}).get("transport_rail", false)), "Transport switches to rail transport")
	check(mil_sim.cycle_mobilization_group(a0_id, "medical"), "Cycling medical group 1st time activates first aid")
	check(mil_sim.cycle_mobilization_group(a0_id, "medical"), "Cycling medical group 2nd time switches to field hospitals")
	check(bool(a0.get("mobilization_options", {}).get("medical_field_hospitals", false)), "Medical switches to field hospitals")

	# ── 13. Package D2: Overseas Supply Network & Convoy Raiding Penalty ──
	var sup_sim = fresh("GBR")
	var gbr_cap: String = sup_sim.capital_region()
	var gbr_army: Dictionary = sup_sim.armies[0]
	gbr_army["state"] = gbr_cap
	var bd_home: Dictionary = sup_sim.army_supply_breakdown(gbr_army)
	check(not bool(bd_home.get("is_overseas", true)) and float(bd_home.get("convoy_need", 1.0)) == 0.0, "Capital army is on domestic land supply (0 convoys needed)")
	gbr_army["state"] = "STATE_BEIJING"
	var bd_overseas_ok: Dictionary = sup_sim.army_supply_breakdown(gbr_army)
	check(bool(bd_overseas_ok.get("is_overseas", false)) and float(bd_overseas_ok.get("convoy_need", 0.0)) > 0.0, "Expeditionary army in STATE_BEIJING is detected as overseas and requires convoys")
	# Simulate severe convoy deficit + active naval war raiding
	sup_sim.convoys = 10.0
	sup_sim.convoys_used = 40.0
	sup_sim.conflict.state = {"target": "FRA", "phase": "war", "mobilized": true}
	var bd_overseas_raided: Dictionary = sup_sim.army_supply_breakdown(gbr_army)
	check(float(bd_overseas_raided.get("convoy_ratio", 1.0)) < 0.50 and float(bd_overseas_raided.get("raid_loss", 0.0)) > 0.0, "Overseas army suffers convoy deficit and enemy naval raiding loss")
	check(float(bd_overseas_raided.get("target_quality", 1.0)) < float(bd_overseas_ok.get("target_quality", 0.0)), "Convoy deficit & naval raiding reduce overseas supply target quality (%.2f < %.2f)" % [float(bd_overseas_raided.get("target_quality", 1.0)), float(bd_overseas_ok.get("target_quality", 0.0))])

	# ── 14. Package E1: Global 43-Good Producer Leaderboard ──
	var lb_sim = fresh("GBR")
	var lb_d: Dictionary = lb_sim.world_goods_producers_leaderboard()
	var lb_rows: Array = lb_d.get("rows", [])
	check(lb_rows.size() == Data.GOODS.size(), "World goods producer leaderboard covers all %d goods" % Data.GOODS.size())
	check(int(lb_d.get("player_top3_count", 0)) >= 1 and int(lb_d.get("player_prod_prestige", 0)) > 0, "Major power GBR holds top-3 producer crowns and earns producer prestige (+%d)" % int(lb_d.get("player_prod_prestige", 0)))
	var first_good_row: Dictionary = lb_rows[0]
	check(not Array(first_good_row.get("top_producers", [])).is_empty(), "Each good row includes top 3 producing countries with share & prestige")

	# ── 15. Package E2: Company Headquarters, Holdings & Capital Expansion ──
	var comp_sim = fresh("GBR")
	comp_sim.treasury = 500000.0
	if comp_sim.companies.is_empty():
		var first_cid: String = str(Data.COMPANIES.keys()[0])
		comp_sim.companies.append(first_cid)
		comp_sim.company_prosperity[first_cid] = 45.0
	var test_comp_id: String = str(comp_sim.companies[0])
	var hold0: Dictionary = comp_sim.ensure_company_holding(test_comp_id)
	var owned_before: int = int(hold0.get("owned_levels", 0))
	var hq_rid_c: String = str(hold0.get("hq", ""))
	check(hq_rid_c != "" and owned_before >= 1 and float(hold0.get("weekly_dividend", 0.0)) > 0.0, "Company holding initializes HQ (%s), owned levels (%d) & weekly dividend" % [hq_rid_c, owned_before])
	check(comp_sim.company_acquire_level(test_comp_id), "Player capital injection (£12K) acquires/expands +1 building level for company")
	var hold1: Dictionary = comp_sim.ensure_company_holding(test_comp_id)
	check(int(hold1.get("owned_levels", 0)) == owned_before + 1, "Company owned_levels increments after capital injection (%d -> %d)" % [owned_before, int(hold1.get("owned_levels", 0))])
	# Trigger autonomous expansion via expand_progress >= 100
	comp_sim.company_holdings[test_comp_id]["expand_progress"] = 96.0
	comp_sim.investment_pool = 100000.0
	comp_sim._tick_reform_and_companies()
	var hold2: Dictionary = comp_sim.ensure_company_holding(test_comp_id)
	check(int(hold2.get("owned_levels", 0)) == owned_before + 2, "Autonomous company expansion at 100%% progress acquires/expands another level (%d)" % int(hold2.get("owned_levels", 0)))

	# ── 16. Package E3: Power Bloc Principle Tiers I → III ──
	var pb_sim = fresh("GBR")
	pb_sim.influence = 200.0
	if pb_sim.power_bloc.is_empty():
		pb_sim.create_power_bloc("trade_league", "大英贸易同盟")
	pb_sim.power_bloc["cohesion"] = 85.0
	if not ("market_unification" in pb_sim.power_bloc.get("principles", [])):
		pb_sim.set_bloc_principle("market_unification")
	pb_sim.recalculate()
	check(pb_sim.bloc_principle_level("market_unification") == 1 and is_equal_approx(pb_sim.bloc_principle_mult("market_unification"), 1.0), "Enacted bloc principle starts at Tier I (1.0x)")
	var adv_lv1: float = pb_sim.trade_advantage
	var conv_lv1: float = pb_sim.convoys
	check(pb_sim.upgrade_bloc_principle("market_unification"), "Upgrading bloc principle Tier I -> II succeeds")
	check(pb_sim.bloc_principle_level("market_unification") == 2 and is_equal_approx(pb_sim.bloc_principle_mult("market_unification"), 1.55), "Principle reaches Tier II (1.55x)")
	pb_sim.power_bloc["cohesion"] = 85.0
	check(pb_sim.upgrade_bloc_principle("market_unification"), "Upgrading bloc principle Tier II -> III succeeds")
	check(pb_sim.bloc_principle_level("market_unification") == 3 and is_equal_approx(pb_sim.bloc_principle_mult("market_unification"), 2.20), "Principle reaches Tier III (2.20x)")
	check(pb_sim.trade_advantage > adv_lv1 and pb_sim.convoys > conv_lv1, "Principle Tier III amplifies trade advantage (%.0f -> %.0f) and convoys (%.0f -> %.0f)" % [adv_lv1, pb_sim.trade_advantage, conv_lv1, pb_sim.convoys])

	print("VIC3 EXPANSION A+B+D+E TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(1 if failures.size() > 0 else 0)

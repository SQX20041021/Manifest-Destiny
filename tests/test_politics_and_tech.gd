extends SceneTree

var checks := 0
var failures: Array[String] = []

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func finish() -> void:
	print("POLITICS & TECH TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

func _initialize() -> void:
	var source = load("res://scripts/simulation.gd")
	var sim = source.new()
	check(sim.has_method("set_tariff"), "World market policy replaces manual import routes")
	check(sim.has_method("privatize"), "Buildings support actual private ownership")
	check(sim.has_method("set_production_method"), "Production methods are implemented")
	if not failures.is_empty():
		finish()
		return
	sim.reset("USA")
	check(sim.player == "USA" and sim.owners.get("STATE_NEW_YORK", "") == "USA", "Selected country controls its own historic regions")
	check(sim.countries.has("CHI") and sim.countries.has("PRU"), "Historical great powers exist in the simulation")
	check(sim.goods.has("copper"), "Copper is a functional market commodity")
	check(sim.trade_capacity > 0, "Trade centers provide world market capacity")
	check(sim.goods.copper.has("world_price"), "World and domestic prices are tracked separately")
	check(sim.set_tariff("copper", 2), "Country can set good-specific tariffs")
	check(not sim.set_tariff("invalid", 1), "Unknown commodities are rejected")
	check(not sim.set_tariff("copper", 9), "Tariff rates are bounded")
	sim.completed_tech.erase("mechanization")
	check(not sim.set_production_method("STATE_NEW_YORK", "textile", "steam"), "Steam production requires the technology")
	sim.completed_tech.append("mechanization")
	var coal_before: float = sim.goods.coal.demand
	check(sim.set_production_method("STATE_NEW_YORK", "textile", "steam"), "Researched steam production can be queued for refit")
	check(sim.queued_refit_index("STATE_NEW_YORK", "textile") >= 0, "Switching PM on active mill enters refit queue")
	check(str(sim.production_methods.get("STATE_NEW_YORK", {}).get("textile", "basic")) == "basic", "PM does not flip before refit finishes")
	for _rw in range(20):
		if str(sim.production_methods.get("STATE_NEW_YORK", {}).get("textile", "basic")) == "steam":
			break
		sim.tick()
		if not sim.active_event.is_empty():
			sim.choose_event(1)
	check(str(sim.production_methods.get("STATE_NEW_YORK", {}).get("textile", "basic")) == "steam", "Steam refit finishes cleanly")
	check(sim.goods.coal.demand > coal_before, "Steam production consumes additional coal")
	var private_before: int = sim.private_levels["STATE_NEW_YORK"].get("textile", 0)
	var cash_before: float = sim.treasury
	check(sim.privatize("STATE_NEW_YORK", "textile"), "A public mill can be privatized")
	check(sim.private_levels["STATE_NEW_YORK"].textile == private_before + 1, "Privatization changes ownership")
	check(sim.treasury > cash_before, "Privatization pays the treasury from investment capital")
	check(not sim.enqueue("STATE_CALIFORNIA", "textile"), "Foreign construction remains prohibited")
	check(sim.enqueue("STATE_NEW_YORK", "copper"), "Copper mines can be queued")
	for _i in range(52):
		sim.tick()
		if not sim.active_event.is_empty():
			sim.choose_event(1)
	check(sim.buildings["STATE_NEW_YORK"].get("copper", 0) > 0, "Copper construction completes and produces under CP cap")
	check(sim.start_law("schools"), "Education reform enters the legislature")
	var support_before: float = sim.law_support("schools")
	check(sim.negotiate_law("gradual"), "A legislative amendment can be negotiated")
	check(sim.law_support("schools") > support_before, "Compromise increases legislative support")
	check(not sim.negotiate_law("funded"), "The same law cannot stack amendments")
	check(sim.movement_support("labor") >= 0, "Political movements derive real support")
	# ── 任务#9 因果模型：选举资格→席位/政治权重→集团逐法支持/反对→组阁与立法 ──
	# 旧断言仅验证修正案加分；以下新断言替代"固定支持分堆叠"的旧行为编码。
	var Politics = load("res://scripts/sim/politics_engine.gd")
	var pol = source.new()
	pol.reset("USA")
	var w_wealth: Dictionary = Politics.political_weights(pol)
	var w_sum := 0.0
	for k in w_wealth:
		w_sum += float(w_wealth[k])
	check(absf(w_sum - 1.0) < 0.01, "Political weights form a normalized seat distribution")
	check(float(w_wealth.get("工业家", 0.0)) > float(w_wealth.get("工会", 0.0)) * 2.0, "Wealth franchise seats capital far above disenfranchised labor")
	pol.enact_law_immediate("suffrage")
	pol._cached_clout_key = ""
	var w_universal: Dictionary = Politics.political_weights(pol)
	check(float(w_universal.get("工会", 0.0)) > float(w_wealth.get("工会", 0.0)) and float(w_universal.get("乡村民众", 0.0)) > float(w_wealth.get("乡村民众", 0.0)), "Universal suffrage shifts seats toward mass groups")
	check(float(w_universal.get("地主", 0.0)) < float(w_wealth.get("地主", 0.0)), "Universal suffrage dilutes landlord seat share")
	var opp = source.new()
	opp.reset("USA")
	check(opp.law_support("graduated_taxation") < opp.law_support("land_tax"), "Aggregated opposition weights lower support for contested laws")
	var ab_before: float = opp.law_support("abolition")
	opp.authority = 100.0
	check(opp.bolster_or_suppress_ig("地主", -1), "Opposing bloc can be suppressed")
	check(opp.law_support("abolition") > ab_before, "Weakening the opposing landlord bloc raises abolition support")
	var cab = source.new()
	cab.reset("USA")
	if not ("工业家" in cab.government_igs):
		cab.toggle_government_ig("工业家")
	var s_ind_in: float = cab.law_support("labor")
	cab.toggle_government_ig("工业家")
	check(cab.law_support("labor") < s_ind_in, "Excluded opposition blocs amplify legislative resistance")
	var labor_before: float = cab.law_support("labor")
	check(cab.toggle_government_ig("工会"), "Supporting bloc can be invited into the cabinet")
	check(cab.law_support("labor") > labor_before, "Cabinet membership amplifies the supporting bloc's weight")
	var seed_sim = source.new()
	seed_sim.reset("USA")
	check(seed_sim.government_igs.size() >= 2, "Seed coalition forms a multi-bloc government")
	var seed_weights: Dictionary = Politics.political_weights(seed_sim)
	var coverage := 0.0
	for g in seed_sim.government_igs:
		coverage += float(seed_weights.get(str(g), 0.0))
	check(coverage >= 0.5, "Seeded coalition commands a majority of political weight")
	var leg0: int = seed_sim.legitimacy()
	check(leg0 > 0, "Seeded government has positive legitimacy")
	seed_sim.radicals += seed_sim.population * 1000000.0 * 0.6
	check(seed_sim.legitimacy() < leg0, "Radical surge erodes legitimacy through the performance channel")
	var empty_gov = source.new()
	empty_gov.reset("USA")
	empty_gov.government_igs = []
	check(empty_gov.legitimacy() == 0, "No cabinet means zero legitimacy")
	var winter: float = sim.cold_level()
	sim.week = 26
	var summer: float = sim.cold_level()
	sim.week = 0
	check(sim.cold_level() > summer, "Northern winter changes cold exposure")
	check(sim.save_game("user://pt-unit.json"), "Campaign saves successfully")
	var loaded = source.new()
	loaded.reset("USA")
	check(loaded.load_game("user://pt-unit.json"), "Campaign save reloads")
	check(loaded.private_levels == sim.private_levels, "Private ownership survives JSON roundtrip")
	check(loaded.production_methods == sim.production_methods, "Production methods survive JSON roundtrip")
	check(loaded.tariffs == sim.tariffs, "Trade policy survives JSON roundtrip")
	var snapshot = sim.snapshot()
	snapshot.population = 1e308
	check(not sim.valid_save(snapshot), "Extreme values cannot overflow the world model")
	var china = source.new()
	china.reset("CHI")
	check(china.player == "CHI" and china.population > 200, "Qing has a distinct starting scenario")
	check(not china.buildings.has("STATE_NEW_YORK"), "Changing country does not retain the USA economy")
	check(china.save_game("user://pt-china.json"), "Another country's campaign can be saved")
	check(loaded.load_game("user://pt-china.json") and loaded.player == "CHI", "Loading restores the selected country")
	# 国家科学院必须由教育法案放行：无公共教育下不得设立
	var acad_sim = source.new()
	acad_sim.reset("CHI")
	check(acad_sim.active_law_in_group("education_system") == "no_schools" and acad_sim.institution_max_level("academies") == 0, "No-public-education law blocks the national academy")
	acad_sim.treasury = 500000.0
	check(not acad_sim.build_institution("academies"), "National academy cannot be founded under no_schools")
	acad_sim.passed_laws.erase("no_schools")
	acad_sim.passed_laws.append("church_schools")
	check(acad_sim.institution_max_level("academies") == 2, "Church schools law allows two academy levels")
	check(acad_sim.build_institution("academies"), "National academy can be founded once education law permits")
	var acad_rate0: float = acad_sim.weekly_research_rate()
	acad_sim.institution_levels["academies"] = 2
	check(acad_sim.weekly_research_rate() > acad_rate0, "Academy funding levels raise the weekly research rate")

	var v3_sim = source.new()
	v3_sim.reset("USA")
	var sch_ch: Dictionary = v3_sim.law_enactment_chances("schools")
	var prob_sum: float = float(sch_ch.success) + float(sch_ch.advance) + float(sch_ch.debate) + float(sch_ch.stall)
	check(absf(prob_sum - 100.0) < 0.5, "Vic3 4-way enactment probabilities sum to 100%% (got %.2f)" % prob_sum)
	v3_sim.authority = 100.0
	check(v3_sim.start_law("schools"), "Starts schools bill for realistic pacing check")
	for _vw in range(25):
		v3_sim.tick()
		if not v3_sim.active_event.is_empty():
			v3_sim.choose_event(0)
	check(not v3_sim.has_law("schools"), "Law enactment takes realistic multi-stage duration (>25w, not 3-month rush)")

	var nospon = source.new()
	nospon.reset("CHI")
	var chi_ch: Dictionary = nospon.law_enactment_chances("schools")
	check(not bool(chi_ch.has_sponsor) and float(chi_ch.success) <= 4.0 and float(chi_ch.stall) >= 30.0, "Zero cabinet sponsor caps success <=4%% and raises stall >=30%% (s=%.1f st=%.1f)" % [float(chi_ch.success), float(chi_ch.stall)])

	var obs_sim = source.new()
	obs_sim.reset("GBR")
	obs_sim.authority = 100.0
	var ft_ch0: Dictionary = obs_sim.law_enactment_chances("free_trade")
	check("地主" in ft_ch0.gov_oppose_igs and float(ft_ch0.gov_oppose_weight) > 0.0, "Opposing cabinet IG appears in gov_oppose_igs")
	var app_pre: int = obs_sim.effective_ig_approval("地主")
	check(obs_sim.start_law("free_trade"), "Starts contested free_trade bill with Landowners in cabinet")
	check(obs_sim.effective_ig_approval("地主") < app_pre, "Debating a hated law reduces opposing IG effective approval (%d -> %d)" % [app_pre, obs_sim.effective_ig_approval("地主")])
	check(obs_sim.cancel_law() and obs_sim.reform == "" and obs_sim.reform_stage == 0 and obs_sim.reform_stalls == 0 and is_zero_approx(obs_sim.reform_enactment_bonus), "cancel_law cleanly withdraws active bill and resets enactment state")
	check(obs_sim.effective_ig_approval("地主") >= app_pre, "Withdrawing contested bill clears live enactment approval penalty")

	var fast_cab = source.new()
	fast_cab.reset("USA")
	fast_cab.government_igs = ["小市民", "知识分子"]
	var ch_fast: Dictionary = fast_cab.law_enactment_chances("schools")
	var slow_cab = source.new()
	slow_cab.reset("USA")
	slow_cab.government_igs = ["小市民", "知识分子", "地主"]
	var ch_slow: Dictionary = slow_cab.law_enactment_chances("schools")
	check(float(ch_slow.gov_oppose_weight) > 0.0 and is_zero_approx(float(ch_fast.gov_oppose_weight)) and float(ch_fast.est_total_weeks) < float(ch_slow.est_total_weeks), "Adding opposing IG into cabinet slows enactment (%.0fw < %.0fw)" % [float(ch_fast.est_total_weeks), float(ch_slow.est_total_weeks)])

	var reb_sim = source.new()
	reb_sim.reset("USA")
	reb_sim.authority = 100.0
	check(reb_sim.start_law("schools"), "Starts bill for enactment bonus save roundtrip")
	reb_sim.reform_enactment_bonus = 10.0
	check(reb_sim.save_game("user://pt-reb.json"), "Saves campaign with reform_enactment_bonus")
	var reb_load = source.new()
	reb_load.reset("USA")
	check(reb_load.load_game("user://pt-reb.json") and is_equal_approx(reb_load.reform_enactment_bonus, 10.0), "reform_enactment_bonus survives SaveCodec roundtrip")

	for id in ["USA", "GBR", "FRA", "PRU", "AUS", "RUS", "CHI", "JAP", "MEX", "BRZ"]:
		var nation = source.new()
		nation.reset(id)
		for i in range(104):
			nation.tick()
			if not nation.active_event.is_empty():
				nation.choose_event(1)
		check(is_finite(nation.gdp) and is_finite(nation.treasury), "%s two-year simulation remains finite" % id)
		check(nation.valid_save(nation.snapshot()), "%s generates a valid campaign save" % id)
	finish()

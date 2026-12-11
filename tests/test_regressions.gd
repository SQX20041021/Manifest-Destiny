extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const DiplomacyEngine = preload("res://scripts/sim/diplomacy_engine.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")

class SaveRecorder:
	extends "res://scripts/simulation.gd"
	var autosaves: int = 0
	func save_game(path: String = "user://campaign.json", skip_validation: bool = false) -> bool:
		if path == "user://autosave.json":
			autosaves += 1
		return super.save_game("user://reg-autosave.json", skip_validation)
	func save_game_async(path: String = "user://autosave.json", skip_validation: bool = true) -> bool:
		if path == "user://autosave.json":
			autosaves += 1
		return true

var failures: Array[String] = []
var checks := 0

func check(value: bool, description: String) -> void:
	checks += 1
	if not value:
		failures.append(description)
		print("FAIL: ", description)

func fresh():
	var sim = Simulation.new()
	sim.reset("USA")
	return sim

func _initialize() -> void:
	var sim = fresh()
	for good in sim.goods:
		check(is_finite(sim.goods[good].price), "Zero-demand good %s has finite price" % good)
	var snap = sim.snapshot()
	snap.population = 1e308
	check(not sim.valid_save(snap), "Extreme population rejected")
	snap = sim.snapshot()
	snap.player = "UNKNOWN"
	check(not sim.valid_save(snap), "Unknown player rejected")
	snap = sim.snapshot()
	snap.tariffs.copper = 99
	check(not sim.valid_save(snap), "Out-of-range tariff rejected")
	snap = sim.snapshot()
	snap.completed_tech = ["railways"]
	check(not sim.valid_save(snap), "Missing tech prerequisite rejected")
	var winter_sim = fresh()
	winter_sim.week = 0
	var winter: float = winter_sim.cold_level()
	winter_sim.week = 26
	var summer: float = winter_sim.cold_level()
	check(winter > summer, "Northern winter is colder than summer")
	var bank = fresh()
	bank.tax_level = 0
	bank.army = 900
	bank.navy = 900
	bank.mil_wage_level = 4
	# 长期赤字生存：零税+庞大军费下 200 周经济保持有限值（不要求自然触发违约——
	# 贸易反馈激活后收入轨迹更健康，是否触线依赖精确财政路径，见下方构造式违约测试）。
	for i in range(200):
		bank.tick()
		if not bank.active_event.is_empty():
			bank.choose_event(1)
	check(is_finite(bank.balance) and is_finite(bank.gdp) and bank.treasury >= -bank.credit_limit * 1.10, "Zero-tax heavy-army run keeps finite economy without unbounded debt")
	check(bank.bankruptcy_weeks >= 0 and bank.default_history >= 0, "Bankruptcy counters stay nonnegative")
	# 构造式违约：直接把国库压过信用线，确定性验证违约重组契约——
	# 公债核销、透支缺口保留为重组负债（不再凭空归零铸钱）、进入违约记忆。
	var bank2 = fresh()
	bank2.bond_debt = 400000.0
	bank2.bond_holders = {"domestic": 250000.0, "foreign": 150000.0}
	# credit_limit 会在 tick 内按 GDP 重算（fresh USA 约 1.6M+），直接把国库压到
	# 远低于任何可能重算值的深度透支，确保触发违约分支。
	bank2.treasury = -3000000.0
	bank2.tick()
	check(bank2.bankruptcy_weeks > 0 and bank2.default_history == 1, "Sovereign default enters restructuring with default memory")
	# 透支缺口保留为重组负债（treasury 仍为负且回到信用线以内），不再凭空归零铸钱；
	# credit_limit 在 tick 内会按 GDP 重算，故用区间断言而非精确相等。
	check(bank2.treasury < 0.0 and bank2.treasury >= -bank2.credit_limit and bank2.treasury > -3000000.0, "Default retains overdraft as restructuring liability (no void cash injection; treasury=%.2f limit=%.2f)" % [bank2.treasury, bank2.credit_limit])
	check(float(bank2.bond_debt) == 0.0, "Default writes off sovereign bonds cleanly")
	check(bank2.credit_quality() < 1.0, "Default history permanently scars credit quality")
	var controller = load("res://scripts/main.gd").new()
	controller.sim = SaveRecorder.new()
	controller.sim.reset("USA")
	for i in range(26):
		if not controller.sim.active_event.is_empty():
			controller.choose_event(1)
		controller.advance_week()
	check(controller.sim.autosaves == 2, "Manual stepping autosaves at weeks 13 and 26")
	controller.sim.week = 38
	controller.sim.active_event = {}
	controller.modal = ""
	controller.paused = true
	controller.set_speed(4)
	check(controller.paused and controller.speed == 0 and controller.sim_speed == 4, "Speed button preset while paused never unpauses")
	controller._process(0.5)
	check(controller.sim.autosaves == 2, "Paused controller ignores timed advance after set_speed")
	controller.toggle_pause()
	check(not controller.paused and controller.speed == 4, "toggle_pause resumes using chosen sim_speed preset")
	for _frame in range(4):
		controller._process(0.5)
		if controller.sim.autosaves == 3:
			break
	check(controller.sim.autosaves == 3, "Timed stepping shares autosave schedule")
	controller.free()

	var PopEngine = load("res://scripts/sim/pop_engine.gd")
	check(PopEngine.get_native_kernel() != null, "C++ NativeSimKernel GDExtension active")
	var eco = fresh()
	check(eco.gdp > 0.0 and float(eco.gdp_breakdown.get("building", 0.0)) > 0.0 and eco.region_gdp.has(eco.capital_region()), "Building-VA GDP breakdown & regional VA populated")
	check(eco.pop_strata_totals.size() == 15 and eco.sol_upper > eco.sol_middle and eco.sol_middle > eco.sol_lower, "15 Pop professions and 3-strata SoL ordered cleanly")
	check(absf((eco.workforce_pop + eco.dependents_pop) - eco.population) < 0.08, "Workforce + dependents sums cleanly to total population")
	var pre_sp_pop: float = eco.population
	var sp_child: String = eco.split_region("STATE_NEW_YORK", "GBR", "南纽约托管区", "ns", 0.35)
	check(sp_child != "" and eco.owners.get(sp_child, "") == "GBR" and eco.population < pre_sp_pop, "Runtime split_region partitions territory & updates population")
	check(eco.transfer_region(sp_child, "FRA") and eco.owners.get(sp_child, "") == "FRA", "Runtime transfer_region updates ownership (child=%s owner=%s error=%s)" % [sp_child, eco.owners.get(sp_child, ""), eco.last_error])
	check(eco.save_game("user://reg-split.json"), "Split campaign saves cleanly")
	var eco_loaded = Simulation.new()
	check(eco_loaded.load_game("user://reg-split.json") and eco_loaded.region_splits.has(sp_child) and eco_loaded.owners.get(sp_child, "") == "FRA", "Split & transfer state roundtrips through SaveCodec v4 (load_error=%s owner=%s)" % [eco_loaded.last_error, eco_loaded.owners.get(sp_child, "")])
	var war = fresh()
	war.influence = 100
	check(war.start_play("MEX", war.countries.MEX.default_region), "Diplomatic play starts")
	war.mobilize()
	for i in range(30):
		war.tick()
		if not war.active_event.is_empty():
			war.choose_event(1)
		if war.conflict.state.is_empty():
			break
	check(war.save_game("user://reg-war.json"), "War campaign saves")
	var war_loaded = fresh()
	check(war_loaded.load_game("user://reg-war.json"), "War campaign loads")
	check(war_loaded.conflict.valid_state(war_loaded.conflict.state, war_loaded.owners, war_loaded.countries), "Conflict state roundtrips validly")
	check(war_loaded.conflict.state.is_empty() or war_loaded.conflict.state.target == war.conflict.state.target, "Conflict target preserved")

	# Input shortage persistence + legacy compatibility + native hole raycasting sanity
	var sh_s = fresh()
	sh_s.good_shortages["coal"] = 0.44
	check(sh_s.save_game("user://reg-shortage.json"), "Campaign with good_shortages saves")
	var sh_l = fresh()
	check(sh_l.load_game("user://reg-shortage.json") and is_equal_approx(float(sh_l.good_shortages.get("coal", 0.0)), 0.44), "good_shortages persists across save/load roundtrip")
	var legacy_snap: Dictionary = sh_s.snapshot()
	legacy_snap.erase("good_shortages")
	check(sh_s.valid_save(legacy_snap), "Older save without good_shortages remains valid")
	var f_leg := FileAccess.open("user://reg-legacy.json", FileAccess.WRITE)
	if f_leg != null:
		f_leg.store_string(JSON.stringify(legacy_snap))
		f_leg.close()
	var sh_leg = fresh()
	check(sh_leg.load_game("user://reg-legacy.json"), "Older save without good_shortages loads cleanly")
	var bad_sh: Dictionary = sh_s.snapshot()
	bad_sh["good_shortages"] = {"coal": 1.75}
	check(not sh_s.valid_save(bad_sh), "Invalid out-of-range good_shortages (>1.0) rejected by SaveCodec")

	# Multi-country 1-year macro stability guard (no Martian GDP collapse, phantom shortage storm, or USA year-1 bankruptcy)
	for eco_cid in ["GBR", "USA"]:
		var m_sim = fresh()
		m_sim.reset(eco_cid)
		var gdp0: float = m_sim.gdp
		for _mw in range(52):
			m_sim.tick()
			if not m_sim.active_event.is_empty():
				m_sim.choose_event(1)
		check(m_sim.bankruptcy_weeks == 0 and m_sim.gdp >= gdp0 * 0.72, "%s maintains macroeconomic stability across 52 weeks (gdp=%.2fM vs %.2fM)" % [eco_cid, m_sim.gdp / 1e6, gdp0 / 1e6])
		check(m_sim.shortage_warnings.size() <= 10 and is_finite(m_sim.balance), "%s avoids phantom shortage spiral (warnings=%d)" % [eco_cid, m_sim.shortage_warnings.size()])

	# Backend audit regressions: fiscal decree works through after-tax ROI; pop/literacy rewards must persist
	var dec_sim = fresh()
	dec_sim.buildings["STATE_NEW_YORK"]["textile"] = 6
	dec_sim.recalculate()
	var roi_before: float = float(dec_sim.region_roi.get("STATE_NEW_YORK", 0.0))
	var tax_before: float = dec_sim.region_sector_tax("STATE_NEW_YORK", "industry")
	dec_sim.authority = 100.0
	dec_sim.toggle_decree("STATE_NEW_YORK", "cut_industry_tax")
	check(dec_sim.region_sector_tax("STATE_NEW_YORK", "industry") < tax_before, "Industrial tax cut lowers regional industry tax rate")
	check(float(dec_sim.region_roi.get("STATE_NEW_YORK", 0.0)) > roi_before, "Industrial tax cut raises after-tax investment ROI (no fiat output bonus)")
	var bonus_sim = fresh()
	PopEngine.step_pops(bonus_sim, false)
	var pop_base: float = bonus_sim.population
	var lit_base: float = bonus_sim.literacy
	PopEngine.grant_population(bonus_sim, 2.0)
	bonus_sim.literacy += 5.0
	PopEngine.step_pops(bonus_sim, false)
	check(bonus_sim.population > pop_base + 1.5, "Population reward persists through weekly demographic step")
	check(bonus_sim.literacy > lit_base + 3.0, "Literacy reward persists through weekly demographic step")
	# Foreign capital ownership roundtrips; household tax cut works via regional burden
	var fc_sim = fresh()
	fc_sim.buildings["STATE_NEW_YORK"]["textile"] = 4
	fc_sim.foreign_capital["STATE_NEW_YORK"] = {"textile": {"GBR": 2}}
	check(fc_sim.save_game("user://reg-fc.json"), "Foreign capital campaign saves")
	var fc_load = Simulation.new()
	check(fc_load.load_game("user://reg-fc.json") and int(fc_load.foreign_capital.get("STATE_NEW_YORK", {}).get("textile", {}).get("GBR", 0)) == 2, "Foreign capital ownership roundtrips through SaveCodec")
	var hh_sim = fresh()
	hh_sim.authority = 100.0
	hh_sim.toggle_decree(hh_sim.capital_region(), "cut_household_tax")
	check(hh_sim.region_household_tax_mod(hh_sim.capital_region()) < 0.0, "Household tax cut lowers regional household burden (disposable-income channel)")
	# 新因果链（#6 改造）：居民减税不再直接加成 SoL（旧 law_sol_bonus 通道已删除），
	# 而是经内核 reg_hh_tax_cut 降低 tax_frac → 下层实付税额下降。旧断言仅查负担系数，
	# 此处补实际税负断言以锁定新通道。
	var hh_ctl = fresh()
	PopEngine.step_pops(hh_sim, false)
	PopEngine.step_pops(hh_ctl, false)
	check(float(hh_sim.pop_economy_summary.get("lower", {}).get("tax_wk", 0.0)) < float(hh_ctl.pop_economy_summary.get("lower", {}).get("tax_wk", 0.0)), "Household tax cut reduces actual lower-strata tax paid via tax_frac (replaces direct SoL bonus)")

	# ── Backend bug-audit regression suite ──
	# 1. Region loss clears queue/foreign_capital/decrees/state_labor; gaining invested region cleans foreign_investments -> save valid
	var xfer = fresh()
	var lost_r := "STATE_MAINE"
	var gain_r: String = str(xfer.countries.MEX.default_region)
	xfer.enqueue(lost_r, "farm", "缅因")
	xfer.foreign_capital[lost_r] = {"farm": {"GBR": 1}}
	xfer.authority = 100.0
	xfer.toggle_decree(lost_r, "road_maintenance")
	xfer.foreign_investments[gain_r] = {"iron": 1}
	xfer.transfer_region(lost_r, "GBR")
	xfer.transfer_region(gain_r, "USA")
	check(not xfer.foreign_capital.has(lost_r) and not xfer.region_decrees.has(lost_r) and not xfer.state_labor.has(lost_r), "Losing region clears foreign_capital, decrees, and state_labor")
	check(not xfer.foreign_investments.has(gain_r), "Acquiring invested region absorbs foreign_investments cleanly")
	var q_has_lost := false
	for qp in xfer.queue:
		if str(qp.get("region", "")) == lost_r:
			q_has_lost = true
	check(not q_has_lost, "Losing region removes pending construction projects")
	check(xfer.save_game("user://reg-xfer.json"), "Save succeeds after region loss & foreign-invested acquisition")

	# 2. split_region clamps private_levels & foreign_capital cleanly
	var sp_sim = fresh()
	sp_sim.buildings["STATE_NEW_YORK"] = {"farm": 4}
	sp_sim.private_levels["STATE_NEW_YORK"] = {"farm": 3}
	sp_sim.foreign_capital["STATE_NEW_YORK"] = {"farm": {"GBR": 1}}
	var sp_id: String = sp_sim.split_region("STATE_NEW_YORK", "MEX", "南纽约", "ns", 0.5)
	check(sp_id != "" and int(sp_sim.private_levels["STATE_NEW_YORK"].get("farm", 0)) + int(sp_sim.foreign_capital.get("STATE_NEW_YORK", {}).get("farm", {}).get("GBR", 0)) <= int(sp_sim.buildings["STATE_NEW_YORK"].get("farm", 0)), "split_region clamps private + foreign capital <= parent buildings")
	check(sp_sim.save_game("user://reg-split.json"), "Save succeeds after split_region with private & foreign capital")

	# 3. repay_bond clamps pay <= bond_debt before treasury check & default clears bond_debt
	var b_sim = fresh()
	b_sim.treasury = 50000.0
	b_sim.bond_debt = 10000.0
	b_sim.bond_holders = {"domestic": 10000.0, "foreign": 0.0}
	b_sim.treasury = 12000.0
	check(b_sim.repay_bond(50000.0) and is_zero_approx(b_sim.bond_debt) and is_equal_approx(b_sim.treasury, 2000.0), "repay_bond(50000) succeeds when bond_debt <= treasury < 50000")
	b_sim.treasury = -b_sim.credit_limit - 100.0
	b_sim.bond_debt = 25000.0
	b_sim.bond_holders = {"domestic": 25000.0, "foreign": 0.0}
	b_sim._tick_events_and_objectives()
	check(is_zero_approx(b_sim.bond_debt) and is_zero_approx(float(b_sim.bond_holders.domestic)), "Sovereign default clears bond_debt and bond_holders")

	# 4. Welfare does not inflate institution_wage_bill; cancelling decree clears relief_wk & decree_edu; same-size law swap invalidates topo_cache
	var welf = fresh()
	welf.institution_levels = {"welfare": 2}
	welf.institution_built = {"welfare": true}
	welf.recalculate()
	check(is_zero_approx(welf.institution_wage_bill), "Welfare cash transfer is not double-counted into institution_wage_bill")
	welf.authority = 100.0
	welf.toggle_decree(welf.capital_region(), "promote_social_mobility")
	PopEngine.step_pops(welf, false)
	check(float(welf.region_pops[welf.capital_region()].get("decree_edu", 0.0)) > 0.0, "Education decree sets decree_edu")
	welf.toggle_decree(welf.capital_region(), "promote_social_mobility")
	PopEngine.step_pops(welf, false)
	check(is_zero_approx(float(welf.region_pops[welf.capital_region()].get("decree_edu", 0.0))), "Removing last decree clears stale decree_edu")
	var law_sim = fresh()
	law_sim.recalculate()
	var ny_lf0: float = float(law_sim.region_labor_factor.get("STATE_NEW_YORK", 0.0))
	law_sim.enact_law_immediate("rights_of_women")
	law_sim.recalculate()
	check(not is_equal_approx(float(law_sim.region_labor_factor.get("STATE_NEW_YORK", 0.0)), ny_lf0), "Same-size law swap invalidates _topo_cache and updates labor_factor")

	# 5. Daily colonial_states countdown is weekly (not 7x/week), assign_commander mismatch is side-effect-free, and dirty-session save loads
	var col_sim = fresh()
	col_sim.colonial_states["STATE_NEBRASKA"] = 10
	col_sim.colonial_pressure["STATE_NEBRASKA"] = 10
	for _d in range(6):
		col_sim.tick_day()
	check(int(col_sim.colonial_states.get("STATE_NEBRASKA", 0)) == 10 and int(col_sim.colonial_pressure.get("STATE_NEBRASKA", 0)) == 10, "Daily ticks before week end do not drain weekly colonial counters")
	col_sim.tick_day()
	check(int(col_sim.colonial_states.get("STATE_NEBRASKA", 0)) == 9 and int(col_sim.colonial_pressure.get("STATE_NEBRASKA", 0)) == 9, "7th day week settlement decrements weekly colonial counters by 1")
	var mil_sim = fresh()
	var cash0: float = mil_sim.treasury
	var gen_id := ""
	for cid_m in mil_sim.commanders:
		if str(mil_sim.commanders[cid_m].role) == "general" and not bool(mil_sim.commanders[cid_m].get("recruited", false)):
			gen_id = str(cid_m)
			break
	if gen_id != "" and not mil_sim.fleets.is_empty():
		var bad_assign := mil_sim.assign_commander(str(mil_sim.fleets[0].id), gen_id)
		check(not bad_assign and is_equal_approx(mil_sim.treasury, cash0) and not bool(mil_sim.commanders[gen_id].get("recruited", false)), "Mismatched assign_commander rejects before spending £15,000")

	var sv_alk = Simulation.new()
	sv_alk.reset("RUS")
	sv_alk.subject_autonomy["ALK"] = 2
	sv_alk.sol = 31.5
	check(sv_alk.save_game("user://reg-rus-alk.json"), "Save succeeds with sol > 30")
	sv_alk.countries["ALK"]["subject_of"] = ""
	check(sv_alk.load_game("user://reg-rus-alk.json"), "Valid save still loads even after active session changed subject ownership")

	# ── 修复回归：贸易流快照反馈、封锁军费入账、AI博弈4周谈判窗口 ──
	var tf_sim = fresh()
	for _tw in range(3):
		tf_sim.tick()
	check(not tf_sim.trade_flows_prev.is_empty(), "Weekly trade flow snapshot (trade_flows_prev) feeds the market solver")
	check(tf_sim.trade_flows_prev != tf_sim.trade_flows or tf_sim.trade_flows.is_empty(), "Snapshot and live flows are distinct stores")
	check(tf_sim.save_game("user://reg-trade-prev.json"), "Trade snapshot campaign saves")
	var tf_load = Simulation.new()
	check(tf_load.load_game("user://reg-trade-prev.json") and not tf_load.trade_flows_prev.is_empty(), "trade_flows_prev roundtrips through SaveCodec")

	var blk = fresh()
	blk.influence = 100
	check(blk.start_play("MEX", blk.countries.MEX.default_region), "Blockade-cost test play starts")
	check(blk.set_blockade(true), "Blockade can be ordered during negotiation phase")
	# 封锁标志需由舰队任务支撑（tick_military 每周按任务重算）：与 UI 开关一致地部署舰队。
	var blk_deployed := false
	if not blk.fleets.is_empty():
		blk_deployed = blk.order_fleet(str(blk.fleets[0].get("id", "")), str(blk.fleets[0].get("node", "channel")), "blockade")
	check(blk_deployed, "Blockading fleet can be deployed during negotiation")
	var exp_blk: float = blk.expenses
	blk._tick_conflict()
	var blk_growth: float = blk.expenses - exp_blk
	var ctl = fresh()
	ctl.influence = 100
	ctl.start_play("MEX", ctl.countries.MEX.default_region)
	var exp_ctl: float = ctl.expenses
	ctl._tick_conflict()
	check(blk_deployed and blk_growth > ctl.expenses - exp_ctl, "Weekly blockade cost is charged into the expense ledger")

	var play_sim = fresh()
	play_sim.reset("GBR")
	var weak_id := ""
	var strong_id := ""
	var weak_army := 1 << 30
	var strong_army := -1
	for c_kv in play_sim.countries:
		var cid_s := str(c_kv)
		if cid_s == str(play_sim.player) or bool(play_sim.countries[c_kv].get("decentralized", false)):
			continue
		var a_n := int(play_sim.countries[c_kv].get("army", 0))
		if a_n < weak_army:
			weak_army = a_n
			weak_id = cid_s
		if a_n > strong_army:
			strong_army = a_n
			strong_id = cid_s
	if weak_id != "" and strong_id != "" and weak_id != strong_id:
		var goal_r := str(play_sim.countries[weak_id].get("default_region", ""))
		var led_a: Dictionary = play_sim.ai_ledger(strong_id)
		var play_d: Dictionary = {"target": weak_id, "region": goal_r, "week": 0, "phase": "negotiation", "own_support": 100.0, "enemy_support": 100.0, "occupation": 0.0, "held_weeks": 0, "att_allies": [], "def_allies": []}
		led_a["play"] = play_d
		play_sim.ai_ledgers[strong_id] = led_a
		for _pw in range(3):
			DiplomacyEngine._step_ai_play(play_sim, strong_id, led_a, play_d)
		check(led_a.has("play"), "AI conquest play waits out the 4-week negotiation window (weeks 1-3 unresolved)")
		check(str(play_sim.owners.get(goal_r, "")) == weak_id, "Target keeps territory during the negotiation window")
		DiplomacyEngine._step_ai_play(play_sim, strong_id, led_a, play_d)
		check(not led_a.has("play") or str(play_d.get("phase", "")) == "war", "Play resolves (or escalates) only once the window elapses")

	# ── 修复回归：hover/selected 变更必须传播到地图签名（sync_stage 会触发）──
	# 此前的实现会在修改 hover_id/selected_id 后立刻执行 _last_cam_sig = _map_sig()
	# 把签名变化原地消费掉，导致高亮网格永远不重建（暂停时卡死在旧区域）。
	var sig_atlas = load("res://scripts/map_painter.gd").new(null, null)
	var sig_ctrl = load("res://scripts/main.gd").new()
	sig_ctrl.sim = fresh()
	sig_ctrl.atlas = sig_atlas
	var base_sig: String = sig_ctrl._map_sig()
	sig_atlas.hover_id = "STATE_NEW_YORK"
	check(sig_ctrl._map_sig() != base_sig, "Hover change propagates to the map signature (sync will fire)")
	var hover_sig: String = sig_ctrl._map_sig()
	sig_atlas.selected_id = "STATE_NEW_YORK"
	check(sig_ctrl._map_sig() != hover_sig, "Selection change propagates to the map signature (sync will fire)")
	sig_ctrl.free()

	# ── 第四轮回归：公司扩股矿床上限 + 殖民施压对 AI 生效 ──
	var co_sim = fresh()
	co_sim.treasury = 100000.0
	if not ("mining" in co_sim.companies):
		co_sim.companies.append("mining")
	co_sim.ensure_company_holding("mining")
	# 掏空总部所在州的煤炭储量 → 注资扩股必须被容量校验拒绝（此前绕过上限直接 +1 级）。
	# hq 取决于公司建筑最多的州（未必是首都），从 holding 里取实际 hq。
	var co_hold: Dictionary = co_sim.company_holdings.get("mining", {})
	var co_cap: String = str(co_hold.get("hq", co_sim.capital_region()))
	co_sim.regions_meta[co_cap]["resources"] = {}
	co_sim.buildings[co_cap]["coal"] = 0
	co_sim.queue.clear()
	var coal_dep: String = co_sim.deposit_key_for_building("coal")
	check(co_sim.effective_deposit_cap(co_cap, coal_dep) == 0, "Test setup: capital coal deposit stripped to zero")
	var co_lvl0: int = int(co_sim.buildings[co_cap].get("coal", 0))
	check(not co_sim.company_acquire_level("mining"), "Company share acquisition respects deposit capacity")
	check(int(co_sim.buildings[co_cap].get("coal", 0)) == co_lvl0, "Rejected company acquisition does not add levels")
	check(co_sim.treasury == 100000.0, "Rejected company acquisition does not charge treasury")

	var cp_a = fresh()
	cp_a.reset("GBR")
	var cp_ai := ""
	for c_kv in cp_a.countries:
		var cid_s2 := str(c_kv)
		if cid_s2 != "GBR" and not bool(cp_a.countries[c_kv].get("decentralized", false)):
			cp_ai = cid_s2
			break
	var cp_rid := "STATE_JAVA"
	if cp_ai != "" and cp_a.regions_meta.has(cp_rid):
		var led_cp: Dictionary = cp_a.ai_ledger(cp_ai)
		if not led_cp.is_empty():
			led_cp["colonies"] = {cp_rid: 50.0}
			cp_a.ai_ledgers[cp_ai] = led_cp
			var owner_cp: String = str(cp_a.owners.get(cp_rid, ""))
			print("colonial pressure probe: owner=", owner_cp)
			DiplomacyEngine.tick_colonies(cp_a, 1.0)
			var prog_pressured: float = float(cp_a.ai_ledgers[cp_ai]["colonies"].get(cp_rid, 100.0))
			var cp_b = fresh()
			cp_b.reset("GBR")
			var led_b: Dictionary = cp_b.ai_ledger(cp_ai)
			led_b["colonies"] = {cp_rid: 50.0}
			cp_b.ai_ledgers[cp_ai] = led_b
			DiplomacyEngine.tick_colonies(cp_b, 1.0)
			var prog_free: float = float(cp_b.ai_ledgers[cp_ai]["colonies"].get(cp_rid, 100.0))
			check(prog_pressured < prog_free, "Colonial pressure visibly slows AI colonization progress (%.2f < %.2f)" % [prog_pressured, prog_free])

	# ── 第五轮回归：war_treaty 关闭不递归 + 观察者危机合法选择 + grain 触发比例 ──
	var wt = fresh()
	wt.start_play("MEX", wt.countries.MEX.default_region)
	wt.conflict.state["phase"] = "settlement"
	wt.conflict.state["enemy_support"] = 10.0
	wt.pending_treaty = wt.build_play_treaty()
	var wt_game = load("res://scripts/main.gd").new()
	wt_game.sim = wt
	wt_game.modal = "war_treaty"
	wt_game.close_modal()
	check(wt_game.modal == "" and wt.pending_treaty.is_empty(), "war_treaty close clears pending treaty without recursion")
	check(str(wt.conflict.state.get("phase", "")) == "war", "war_treaty close restores war phase (reject semantics)")
	check(float(wt.conflict.state.get("enemy_support", 0.0)) >= 18.0, "war_treaty reject floors enemy support like reject_treaty")
	wt_game.free()

	var obs = fresh()
	obs.reset("GBR")
	obs.civil_war_crisis = {"active": true, "kind": "revolution", "label": "革命危机", "progress": 100.0, "pending_choice": true, "target_law": "suffrage", "rebel_igs": ["工会"], "seceding_regions": ["STATE_NEW_YORK"]}
	obs.resolve_civil_war_crisis("concede")
	check(not obs.civil_war_crisis.has("pending_choice"), "Observer concede resolves crisis cleanly (no suppress fallback war)")

	var gs_a = fresh()
	gs_a.world_prices["grain"] = 18.0
	var gs_ok_low: bool = CommonEvents.cond_ok(gs_a, {"id": "grain_price_spike", "cond": "grain_shortage", "weight": 1, "cooldown": 1, "trigger_mode": "periodic"})
	check(not gs_ok_low, "grain_shortage cond is false below price ratio 1.22 (was always-true absolute compare)")
	gs_a.world_prices["grain"] = 30.0
	check(CommonEvents.cond_ok(gs_a, {"id": "grain_price_spike", "cond": "grain_shortage", "weight": 1, "cooldown": 1, "trigger_mode": "periodic"}), "grain_shortage cond true above 1.22x base")

	# ── 第六轮回归：高时代科技与二阶法案存档完整性校验 + AI历史大势演进 ──
	var sv_p = fresh()
	sv_p.research = "medicine"
	sv_p.research_progress = 4950.0 # 高于旧 2.6x 误杀上限 4680，仍低于真实 era-scaled tech_effective_cost
	sv_p.reform = "banking_law"
	sv_p.reform_progress = 20.4 # 高于基础 weeks=20，处于二阶法案 21 周合法审议期内
	sv_p.foreign_investments["STATE_NEW_YORK"] = {"textile": 1} # 模拟已吞并原外资州
	check(sv_p.save_game("user://reg-prog-integrity.json"), "Save succeeds during late-stage era-scaled research, tier-2 law debate, and annexed FDI (%s)" % sv_p.last_error)
	var sv_p_ld = Simulation.new()
	check(sv_p_ld.load_game("user://reg-prog-integrity.json") and sv_p_ld.research == "medicine" and sv_p_ld.reform == "banking_law", "Era-scaled research & tier-2 law save reloads intact")

	var hist_sim = fresh()
	hist_sim.reset("BEL")
	hist_sim.week = 480
	hist_sim.countries["USA"]["gdp"] = 30.0
	var rel_mex0: int = DiplomacyEngine.ai_relation(hist_sim, "USA", "MEX")
	DiplomacyEngine.tick_ai_strategic_inclinations(hist_sim)
	var rel_mex1: int = DiplomacyEngine.ai_relation(hist_sim, "USA", "MEX")
	check(rel_mex1 < rel_mex0, "AI strategic inclinations organically cool USA-MEX border relations (%d -> %d)" % [rel_mex0, rel_mex1])
	var us_goal: String = DiplomacyEngine._border_goal(hist_sim, "USA", "MEX")
	check(us_goal in DiplomacyEngine.ai_desired_states(hist_sim, "USA"), "AI border goal prefers strategic ambition state (%s)" % us_goal)
	# 若敌对强国担保小国，和平并合必须被阻断（体现非硬脚本的博弈弹性）
	DiplomacyEngine.ai_set_pact(hist_sim, "GBR", "TEX", "guarantee_independence")
	DiplomacyEngine.ai_set_relation(hist_sim, "GBR", "USA", -25)
	check(not DiplomacyEngine._try_ai_peaceful_union(hist_sim, "USA", "TEX", 25), "Rival Great Power guarantee blocks peaceful annexation (emergent sandbox diplomacy)")

	print("REGRESSION TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

extends SceneTree

var Conflict
var failures: Array[String] = []
var checks: int = 0

func check(condition: bool, description: String) -> void:
	checks += 1
	if not condition:
		failures.append(description)
		print("FAIL: ", description)

func countries() -> Dictionary:
	return {"USA": {"name": "美国"}, "MEX": {"name": "墨西哥"}, "GBR": {"name": "英国"}}

func owners() -> Dictionary:
	return {"NY": "USA", "CA": "MEX", "AZ": "MEX", "ON": "GBR"}

func fresh():
	var conflict = Conflict.new()
	check(conflict.start_play("USA", "MEX", "CA", owners(), countries(), {"MEX": -20}), "Start a valid diplomatic play")
	return conflict

func war(mobilized: bool = true):
	var conflict = fresh()
	if mobilized:
		conflict.mobilize()
	for i in range(4):
		conflict.tick(100, 100, 0, 0, 1, 0, -20)
	check(conflict.state.phase == "war", "Negotiation escalates after four weeks")
	return conflict

func finite_between(value, minimum: float, maximum: float) -> bool:
	return (typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT) and is_finite(float(value)) and value >= minimum and value <= maximum

func saved_states_match(actual: Dictionary, expected: Dictionary) -> bool:
	if actual.size() != expected.size():
		return false
	for key in expected:
		if not actual.has(key):
			return false
		var left = actual[key]
		var right = expected[key]
		if key in ["own_support", "enemy_support", "occupation", "casualties", "enemy_casualties", "maneuvers", "mobilizing_days"]:
			# JSON rounds doubles; allow only tiny absolute error in continuous values.
			if not finite_between(left, 0, 1e12) or not finite_between(right, 0, 1e12):
				return false
			if absf(float(left) - float(right)) > 1e-10:
				return false
		elif key in ["week", "held_weeks"]:
			# JSON's integral floats represent the same counters, but never round them.
			if not finite_between(left, 0, 1e6) or not finite_between(right, 0, 1e6):
				return false
			if left != right or float(left) != floorf(float(left)):
				return false
		elif typeof(left) != typeof(right) or left != right:
			return false
	return true

func check_bounds(conflict) -> void:
	if conflict.state.is_empty():
		return
	for key in ["own_support", "enemy_support", "occupation"]:
		check(finite_between(conflict.state[key], 0, 100), "%s remains finite in 0–100" % key)
	for key in ["casualties", "enemy_casualties"]:
		check(finite_between(conflict.state[key], 0, 1e12), "%s remains finite and nonnegative" % key)

func test_start_and_orders() -> void:
	var conflict = Conflict.new()
	var map = owners()
	var nations = countries()
	var relations = {"MEX": -20}
	check(conflict is RefCounted, "Conflict is standalone RefCounted")
	check(conflict.state.is_empty(), "Initial state is empty")
	for request in [["USA", "USA", "NY"], ["USA", "MEX", "NY"], ["USA", "XXX", "CA"], ["XXX", "MEX", "CA"], ["USA", "MEX", "missing"], ["USA", "MEX", "ON"]]:
		check(not conflict.start_play(request[0], request[1], request[2], map, nations, relations), "Invalid play rejected: %s" % str(request))
		check(not conflict.last_error.is_empty() and conflict.state.is_empty(), "Invalid play gives reason without creating state")
	check(not conflict.mobilize(), "Mobilization needs an active play")
	check(not conflict.set_stance("offensive"), "Stance needs an active play")
	check(not conflict.set_blockade(true), "Blockade needs an active play")
	check(not conflict.enforce_goal(map).success, "No annexation without a play")
	check(not conflict.peace().success, "No peace without a play")
	check(not conflict.concede(map).resolved, "No concession without a play")
	var idle = conflict.tick(100, 100, 20, 10, 1, 0, 0)
	check(idle == {"message": "", "ended": false, "prestige_delta": 0, "weekly_cost": 0.0}, "Idle tick is a complete no-op result")
	check(conflict.start_play("USA", "MEX", "CA", map, nations, relations), "Valid play starts without declared-interest dependency")
	check(conflict.last_error == "", "Success clears stale error")
	check(conflict.state.phase == "negotiation" and conflict.state.week == 0, "Initial phase and week")
	check(conflict.state.player == "USA" and conflict.state.target == "MEX" and conflict.state.goal_region == "CA", "Initial identities")
	check(conflict.state.own_support == 100.0 and conflict.state.enemy_support == 100.0, "Initial support is full")
	check(conflict.state.occupation == 0 and conflict.state.held_weeks == 0, "Initial occupation and holding period are zero")
	check(not conflict.state.mobilized and not conflict.state.blockade and not conflict.state.goal_enforced, "Initial flags are false")
	check(conflict.state.casualties == 0 and conflict.state.enemy_casualties == 0 and conflict.state.stance == "balanced", "Initial losses and stance")
	check(not conflict.state.last_message.is_empty(), "Play has a chronicle message")
	check(not conflict.state.has("countries") and not conflict.state.has("relations") and not conflict.state.has("owners"), "No duplicated country or world data")
	var snapshot = conflict.state.duplicate(true)
	check(not conflict.start_play("USA", "GBR", "ON", map, nations, relations), "Cannot replace an active play")
	check(conflict.state == snapshot, "Rejected play preserves active state")
	check(conflict.mobilize() and conflict.state.mobilized, "Mobilization works in negotiation")
	check(conflict.state.mobilizing_days == 14.0, "Mobilization begins with 14 days delay")
	conflict.tick(100, 100, 0, 0, 1, 0, -20)
	check(conflict.state.mobilizing_days == 7.0, "Mobilizing days decrements by 7 per weekly tick")
	conflict.tick(100, 100, 0, 0, 1, 0, -20)
	check(conflict.state.mobilizing_days == 0.0, "Mobilization completes after two weeks")
	check(conflict.set_stance("offensive") and conflict.state.stance == "offensive", "Offensive stance accepted")
	check(not conflict.set_stance("reckless") and conflict.state.stance == "offensive", "Unknown stance rejected without mutation")
	check(conflict.set_stance("defensive") and conflict.set_stance("balanced"), "All valid stances accepted")
	check(conflict.set_blockade(true) and conflict.state.blockade, "Blockade can be ordered in negotiation")
	check(conflict.set_blockade(false) and not conflict.state.blockade, "Blockade can be cancelled")
	check(map == owners() and nations == countries() and relations == {"MEX": -20}, "Orders never mutate world data")
	conflict.reset()
	check(conflict.state.is_empty() and conflict.last_error == "", "Reset clears state and error")

func test_negotiated_settlement() -> void:
	var conflict = fresh()
	var map = owners()
	for i in range(3):
		var event = conflict.tick(300, 100, 0, 0, 1, 0, 60)
		check(conflict.state.phase == "negotiation" and event.message == "", "Negotiation does not end or spam messages early")
	check(not conflict.can_enforce(), "Negotiation cannot transfer a goal")
	var event = conflict.tick(300, 100, 0, 0, 1, 0, 60)
	check(conflict.state.phase == "settlement" and conflict.state.occupation == 100, "Friendly overwhelmed target concedes peacefully")
	check(not event.ended and event.prestige_delta == 0 and not event.message.is_empty(), "Settlement awaits explicit enforcement without automatic reward")
	check(map == owners() and conflict.state.casualties == 0, "Negotiated settlement changes no ownership or casualties")
	check(conflict.can_enforce(), "Negotiated goal can be enforced")
	check(not conflict.mobilize() and not conflict.set_blockade(true), "Settlement rejects operational orders")
	check(not conflict.peace().success, "Unenforced negotiated goal is not silently discarded by peace")
	var settled = conflict.state.duplicate(true)
	check(conflict.tick(300, 100, 0, 0, 1, 0, 60).message == "" and conflict.state == settled, "Awaiting settlement is stable and silent")
	var result = conflict.enforce_goal(map)
	check(result.success and result.prestige == 5 and not result.message.is_empty(), "Explicit settlement enforcement rewards once")
	check(map == {"NY": "USA", "CA": "USA", "AZ": "MEX", "ON": "GBR"}, "Only intended goal transfers in place")
	check(conflict.state.is_empty(), "Settlement enforcement resolves the play")
	check(not conflict.enforce_goal(map).success, "Cannot repeat settlement enforcement")
	for powers in [[100, 100, 100], [300, 100, 59], [0, 0, 100]]:
		var other = fresh()
		for i in range(4):
			other.tick(powers[0], powers[1], 0, 0, 1, 0, powers[2])
		check(other.state.phase == "war", "Friendship alone, strength alone, or zero force cannot force diplomatic concession")

func test_war_progress_and_modifiers() -> void:
	var conflict = war()
	check(conflict.mobilize() and conflict.set_blockade(true) and conflict.set_blockade(false), "Operational orders also work in war")
	var first = conflict.tick(100, 100, 0, 0, 1, 0, -20)
	check(conflict.state.occupation > 0 and conflict.state.casualties > 0 and conflict.state.enemy_casualties > 0, "Combat advances occupation and records both sides' losses")
	check(conflict.state.own_support < 100 and conflict.state.enemy_support < 100, "War reduces both supports")
	check(first.weekly_cost == 0.0, "Mobilization is billed via the budget ledger, not the weekly conflict cost")
	check(first.message == "", "Ordinary weekly combat does not spam the chronicle")
	var duration = 1
	while not conflict.state.is_empty() and conflict.state.phase == "war" and duration < 40:
		var event = conflict.tick(100, 100, 0, 0, 1, 0, -20)
		check(event.has("message") and event.has("ended") and event.has("prestige_delta") and event.has("weekly_cost"), "Weekly result obeys contract")
		check_bounds(conflict)
		duration += 1
	check(duration >= 8 and duration <= 30, "Equal-force war has a nontrivial bounded duration")
	check(conflict.state.is_empty() or conflict.state.phase == "settlement", "War resolves rather than remaining endless")
	print("Balanced-force combat duration: %d weeks" % duration)
	var balanced = war()
	var offensive = war()
	var defensive = war()
	var unsupplied = war()
	var winter = war()
	var unmobilized = war(false)
	offensive.set_stance("offensive")
	defensive.set_stance("defensive")
	for instance in [balanced, offensive, defensive]:
		instance.tick(100, 100, 0, 0, 1, 0, -20)
	unsupplied.tick(100, 100, 0, 0, 0, 0, -20)
	winter.tick(100, 100, 0, 0, 1, 1, -20)
	var cheap = unmobilized.tick(100, 100, 0, 0, 1, 0, -20)
	check(offensive.state.occupation > balanced.state.occupation and defensive.state.occupation < balanced.state.occupation, "Stances change combat, not just labels")
	check(offensive.state.casualties > balanced.state.casualties and defensive.state.casualties < balanced.state.casualties, "Offensive risk and defensive protection change losses")
	check(unsupplied.state.occupation < balanced.state.occupation and winter.state.occupation < balanced.state.occupation, "Supply shortage and cold reduce performance")
	check(unmobilized.state.occupation < balanced.state.occupation and unmobilized.state.own_support < balanced.state.own_support, "Unmobilized country still fights but is greatly weakened")
	check(cheap.weekly_cost == 0.0, "No extra mobilization cost for an uncalled army")
	var blocked = war()
	var weak_fleet = war()
	var no_fleet = war()
	blocked.set_blockade(true)
	weak_fleet.set_blockade(true)
	no_fleet.set_blockade(true)
	var fleet_cost = blocked.tick(100, 100, 20, 5, 1, 0, -20)
	weak_fleet.tick(100, 100, 5, 20, 1, 0, -20)
	no_fleet.tick(100, 100, 0, 0, 1, 0, -20)
	check(blocked.state.enemy_support < balanced.state.enemy_support, "Superior blockade adds enemy war pressure")
	check(weak_fleet.state.enemy_support == balanced.state.enemy_support and no_fleet.state.enemy_support == balanced.state.enemy_support, "Inferior or absent fleet cannot generate blockade pressure")
	check(fleet_cost.weekly_cost == 1000.0, "Deployed blockade fleet bills weekly cost (navy * 50)")
	var counter = war()
	counter.state.occupation = 80.0
	counter.state.held_weeks = 1
	counter.tick(20, 400, 0, 0, 1, 0, -20)
	check(counter.state.occupation < 75 and counter.state.held_weeks == 0 and counter.state.own_support < 100, "Counteroffensive retakes occupation, resets hold, and damages own support")

func test_enforcement_and_resolution() -> void:
	var conflict = war()
	var map = owners()
	check(not conflict.can_enforce() and not conflict.enforce_goal(map).success, "Cannot freely annex an unoccupied goal")
	conflict.state.occupation = 74.99
	conflict.state.held_weeks = 2
	check(not conflict.can_enforce(), "Occupation threshold is at least 75")
	conflict.state.occupation = 75.0
	conflict.state.held_weeks = 1
	check(not conflict.can_enforce(), "Occupation must be held for two weekly ticks")
	conflict.state.held_weeks = 0
	conflict.tick(300, 50, 0, 0, 1, 0, -20)
	check(conflict.state.held_weeks == 1 and not conflict.can_enforce(), "First held week is insufficient")
	conflict.tick(300, 50, 0, 0, 1, 0, -20)
	check(conflict.can_enforce(), "Second consecutive held week unlocks enforcement")
	var changed = owners()
	changed.CA = "GBR"
	var previous = conflict.state.duplicate(true)
	check(not conflict.enforce_goal(changed).success and changed.CA == "GBR" and conflict.state == previous, "Ownership race rejects enforcement without side effects")
	changed.erase("CA")
	check(not conflict.enforce_goal(changed).success, "Missing goal cannot be annexed")
	var support = conflict.state.enemy_support
	var result = conflict.enforce_goal(map)
	check(result.success and result.prestige == 5, "War enforcement grants one prestige reward")
	check(conflict.state.phase == "war" and conflict.state.goal_enforced, "Enforcing during war does not end war")
	check(conflict.state.enemy_support < support, "War enforcement pressures enemy support")
	check(map.CA == "USA" and map.NY == "USA" and map.AZ == "MEX" and map.ON == "GBR", "War enforcement transfers exactly the intended region")
	check(not conflict.can_enforce() and not conflict.enforce_goal(map).success, "Repeated enforcement is rejected")
	check(conflict.valid_state(conflict.state, map, countries()), "Enforced wartime state validates against new ownership")
	check(conflict.peace().success and conflict.state.is_empty(), "An enforced goal permits immediate negotiated peace")
	check(map.CA == "USA", "Peace does not undo an enforced goal")
	var withdrawal = fresh()
	var untouched = owners()
	var surrender = withdrawal.concede(untouched)
	check(surrender.resolved and surrender.kind == "concession" and surrender.prestige == -5 and not surrender.message.is_empty(), "Strategic withdrawal returns concession event")
	check(withdrawal.state.is_empty() and untouched == owners(), "Withdrawal never transfers player-owned territory")
	var white_peace = war()
	check(not white_peace.peace().success and not white_peace.last_error.is_empty(), "Early white peace rejected with a reason")
	while white_peace.state.week < 12:
		white_peace.tick(100, 100, 0, 0, 1, 0, -20)
	check(white_peace.peace().success and white_peace.state.is_empty(), "Week 12 unlocks white peace")
	check(untouched == owners(), "White peace has no hidden territorial effects")
	var defeat = war(false)
	var ended = {}
	for i in range(30):
		ended = defeat.tick(20, 400, 0, 0, 0, 1, -20)
		check_bounds(defeat)
		if ended.ended:
			break
	check(ended.ended and ended.prestige_delta < 0 and not ended.message.is_empty() and defeat.state.is_empty(), "Exhausted own support ends in defeat and clears state")
	check(defeat.tick(20, 400, 0, 0, 0, 1, -20).prestige_delta == 0, "Defeat reward cannot repeat")
	var victory = war()
	victory.state.enemy_support = 0.1
	var outcome = victory.tick(100, 100, 0, 0, 1, 0, -20)
	check(not outcome.ended and victory.state.phase == "settlement" and victory.can_enforce(), "Enemy exhaustion offers enforceable settlement, not silent annexation")
	check(victory.enforce_goal(untouched).success and victory.state.is_empty(), "Exhaustion settlement resolves explicitly")
	var exhausted = war()
	exhausted.state.own_support = 0.0
	exhausted.state.enemy_support = 0.0
	check(exhausted.tick(100, 100, 0, 0, 1, 0, -20).ended and exhausted.state.is_empty(), "Simultaneous exhaustion cannot award a free victory")

func test_numerical_inputs_and_determinism() -> void:
	for values in [[-100.0, -50.0, -10.0, -2.0, -5.0, 5.0, 1000.0], [1e308, 1e308, 1e308, 1e308, 1e308, -1e308, -1e308], [NAN, INF, -INF, NAN, NAN, INF, NAN]]:
		var conflict = war()
		conflict.set_blockade(true)
		for i in range(32):
			var result = conflict.tick(values[0], values[1], values[2], values[3], values[4], values[5], values[6])
			check(finite_between(result.weekly_cost, 0, 1e12), "Extreme input cannot overflow weekly cost")
			check_bounds(conflict)
			if conflict.state.is_empty() or conflict.state.phase == "settlement":
				break
		check(conflict.state.is_empty() or conflict.state.phase == "settlement", "Extreme inputs cannot create an endless active war")
	var left = war()
	var right = war()
	for i in range(10):
		check(left.tick(125, 100, 30, 10, 0.85, 0.2, -20) == right.tick(125, 100, 30, 10, 0.85, 0.2, -20), "Weekly events are deterministic")
		check(left.state == right.state, "Identical inputs produce identical state")


func test_localized_messages() -> void:
	var c = Conflict.new()
	var cdefs := {"USA": {"name": "美利坚合众国"}, "MEX": {"name": "墨西哥"}}
	var rdefs := {"STATE_CALIFORNIA": {"name": "上加利福尼亚"}}
	var wmap := {"STATE_CALIFORNIA": "MEX"}
	var ok = c.start_play("USA", "MEX", "STATE_CALIFORNIA", wmap, cdefs, {"MEX": -20}, rdefs)
	check(ok, "Localized start_play succeeds")
	var start_msg := str(c.state.last_message)
	check(not ("USA" in start_msg) and not ("MEX" in start_msg) and not ("STATE_" in start_msg), "Diplomatic play start message uses localized names: %s" % start_msg)
	check("墨西哥" in start_msg and "上加利福尼亚" in start_msg, "Diplomatic play start message includes country and region names")

	var dipped = Conflict.new()
	dipped.start_play("USA", "MEX", "STATE_CALIFORNIA", wmap, cdefs, {"MEX": 80}, rdefs)
	var dip_res = {}
	for _wi in range(4):
		dip_res = dipped.tick(300, 100, 0, 0, 1, 0, 80)
	check(not ("MEX" in str(dip_res.message)) and not ("STATE_" in str(dip_res.message)) and "上加利福尼亚" in str(dip_res.message), "Diplomatic backing-down message uses localized names: %s" % str(dip_res.message))

	for _wi in range(4):
		c.tick(200, 50, 0, 0, 1, 0, -20)
	var front_res = c.tick(250, 20, 0, 0, 1, 0, -20)
	check(not ("STATE_" in str(front_res.message)), "Front advance message never leaks raw STATE_ ID: %s" % str(front_res.message))
	c.state.occupation = 85.0
	c.state.held_weeks = 2
	var enf = c.enforce_goal(wmap.duplicate(true))
	check(enf.success and not ("STATE_" in str(enf.message)) and not ("USA" in str(enf.message)) and "上加利福尼亚" in str(enf.message), "Enforcement message uses localized names: %s" % str(enf.message))

	var w2 = Conflict.new()
	w2.start_play("USA", "MEX", "STATE_CALIFORNIA", wmap, cdefs, {"MEX": -20}, rdefs)
	var conc = w2.concede(wmap)
	check(conc.resolved and not ("STATE_" in str(conc.message)) and "上加利福尼亚" in str(conc.message), "Concession message uses localized region name: %s" % str(conc.message))

func test_save_validation() -> void:
	var conflict = fresh()
	var map = owners()
	var nations = countries()
	var original = conflict.state.duplicate(true)
	check(conflict.valid_state({}, map, nations), "Empty save state is valid")
	check(conflict.valid_state(original, map, nations), "Fresh play is valid")
	for malformed in [null, [], "war", 12, true, {"phase": "war"}]:
		check(not conflict.valid_state(malformed, map, nations), "Malformed top-level state rejected: %s" % str(malformed))
	for key in original:
		var missing = original.duplicate(true)
		missing.erase(key)
		check(not conflict.valid_state(missing, map, nations), "Missing required field rejected: %s" % key)
		for value in [null, [], {"unexpected": []}]:
			var nested = original.duplicate(true)
			nested[key] = value
			check(not conflict.valid_state(nested, map, nations) and not conflict.last_error.is_empty(), "Malformed field safely rejected: %s = %s" % [key, str(value)])
	var mutations = {
		"phase": ["peace", "", 5], "player": ["MEX", "XXX", ""], "target": ["USA", "XXX"],
		"goal_region": ["NY", "ON", "missing"], "week": [-1, 1.5, INF, 1e308, "4", 4],
		"mobilized": [1, "true"], "blockade": [0, "false"], "goal_enforced": [1, "true", true],
		"own_support": [-0.1, 100.1, NAN, INF, "50", true], "enemy_support": [-1, 101, -INF],
		"occupation": [-1, 101, NAN, 20], "held_weeks": [-1, 0.5, 1, INF],
		"casualties": [-1, INF, 1e308, 1], "enemy_casualties": [-1, NAN, 1],
		"stance": ["reckless", "", 0], "last_message": [null, 1, []],
		"escalation_phase": ["invalid", "", 0, null], "maneuvers": [-1.0, NAN, INF, 10001.0], "mobilizing_days": [-1.0, NAN, INF, 10001.0]
	}
	for key in mutations:
		for value in mutations[key]:
			var candidate = original.duplicate(true)
			candidate[key] = value
			check(not conflict.valid_state(candidate, map, nations), "Invalid %s rejected: %s" % [key, str(value)])
	var extra = original.duplicate(true)
	extra.extra_country_data = {"country": nations}
	check(not conflict.valid_state(extra, map, nations), "Unknown nested fields cannot bypass validation")
	var live = war()
	for i in range(6):
		live.tick(130, 100, 0, 0, 1, 0, -20)
	var payload = JSON.parse_string(JSON.stringify(live.state))
	check(typeof(live.state.week) == TYPE_INT and typeof(live.state.held_weeks) == TYPE_INT, "Live counters are integers")
	check(typeof(payload.week) == TYPE_FLOAT and typeof(payload.held_weeks) == TYPE_FLOAT, "JSON fixture converts integer fields to floats")
	check(live.valid_state(payload, map, nations), "JSON round-trip permits integral float counters")
	check(saved_states_match(payload, live.state), "JSON preserves exact discrete fields and approximate continuous values")
	# Ensure the comparison cannot hide changed fields, fractional counters, or types.
	for key in payload:
		var changed = payload.duplicate(true)
		if key in ["week", "held_weeks"]:
			changed[key] += 1e-11
		elif typeof(changed[key]) == TYPE_FLOAT:
			changed[key] += 1e-6
		elif typeof(changed[key]) == TYPE_BOOL:
			changed[key] = not changed[key]
		else:
			changed[key] += "_changed"
		check(not saved_states_match(changed, live.state), "Save comparison detects changed %s" % key)
		changed[key] = []
		check(not saved_states_match(changed, live.state), "Save comparison rejects wrong type for %s" % key)
	for value in [NAN, INF, -INF]:
		var changed = payload.duplicate(true)
		changed.occupation = value
		check(not saved_states_match(changed, live.state), "Save comparison rejects non-finite values")
	var restored = Conflict.new()
	if restored.valid_state(payload, map, nations):
		restored.state = payload
	var enforceable_in_war = false
	for i in range(32):
		var restored_event = restored.tick(130, 100, 0, 0, 1, 0, -20)
		var live_event = live.tick(130, 100, 0, 0, 1, 0, -20)
		check(restored_event == live_event, "Loaded simulation emits identical events, costs, and rewards")
		check(saved_states_match(restored.state, live.state), "Loaded state continues deterministic simulation")
		check(restored.can_enforce() == live.can_enforce(), "Loaded simulation makes identical enforcement decisions")
		check(live.valid_state(live.state, map, nations) and restored.valid_state(restored.state, map, nations), "Both continuing states remain valid")
		if live.state.is_empty() or live.state.phase == "settlement":
			break
		enforceable_in_war = enforceable_in_war or live.can_enforce()
		# Exercise nonzero held counters and cumulative JSON rounding, not just one tick.
		payload = JSON.parse_string(JSON.stringify(restored.state))
		check(restored.valid_state(payload, map, nations), "Repeated save remains loadable")
		restored.state = payload
	check(enforceable_in_war, "Round-trip continuation crosses the wartime enforcement threshold")
	check(live.state.get("phase") == "settlement" and restored.state.get("phase") == "settlement", "Both simulations reach settlement on the same week")
	var bad_hold = live.state.duplicate(true)
	bad_hold.occupation = 50.0
	bad_hold.held_weeks = 2
	check(not live.valid_state(bad_hold, map, nations), "Cannot restore a holding period below occupation threshold")
	bad_hold = live.state.duplicate(true)
	bad_hold.held_weeks = bad_hold.week + 1
	check(not live.valid_state(bad_hold, map, nations), "Holding period cannot exceed elapsed time")
	var restored_map = map.duplicate(true)
	var live_map = map.duplicate(true)
	var restored_result = restored.enforce_goal(restored_map)
	var live_result = live.enforce_goal(live_map)
	check(restored_result == live_result and live_result.success and live_result.prestige == 5, "Loaded settlement enforces with identical outcome and reward")
	check(restored_map == live_map and live_map == {"NY": "USA", "CA": "USA", "AZ": "MEX", "ON": "GBR"}, "Loaded enforcement transfers only the same goal")
	check(restored.state.is_empty() and live.state.is_empty(), "Both simulations clear state after settlement enforcement")
	check(not restored.enforce_goal(restored_map).success and not live.enforce_goal(live_map).success, "Loading cannot duplicate the enforcement reward")
	var settlement = fresh()
	for i in range(4):
		settlement.tick(300, 100, 0, 0, 1, 0, 60)
	check(settlement.valid_state(JSON.parse_string(JSON.stringify(settlement.state)), map, nations), "Negotiated settlement survives JSON validation")
	var bad_settlement = settlement.state.duplicate(true)
	bad_settlement.occupation = 74.0
	check(not settlement.valid_state(bad_settlement, map, nations), "Settlement must have enforceable occupation")
	var enforced = war()
	enforced.state.week = 8
	enforced.state.occupation = 90.0
	enforced.state.held_weeks = 2
	enforced.enforce_goal(map)
	check(enforced.valid_state(JSON.parse_string(JSON.stringify(enforced.state)), map, nations), "Enforced goal survives JSON validation")
	check(not enforced.valid_state(enforced.state, owners(), nations), "Enforced goal must actually belong to player")
	check(not conflict.valid_state(original, map, nations), "Unenforced goal must still belong to target")
	check(conflict.state == original, "Validation never replaces active state")

func test_invalid_owner_saves() -> void:
	var conflict = fresh()
	var original = conflict.state.duplicate(true)
	var enforced = war()
	enforced.state.week = 8
	enforced.state.occupation = 90.0
	enforced.state.held_weeks = 2
	enforced.enforce_goal(owners())
	for candidate in [original, enforced.state]:
		for value in [null, [], {}, 1, 1.0, true, NAN, INF, "", "XXX"]:
			var map = owners()
			map.CA = value
			var before = candidate.duplicate(true)
			var accepted = conflict.valid_state(candidate, map, countries())
			check(not accepted and not conflict.last_error.is_empty(), "Malformed goal owner is safely rejected: %s" % str(value))
			check(candidate == before and conflict.state == original, "Rejected save leaves candidate and active state untouched")

func _initialize() -> void:
	if not FileAccess.file_exists("res://scripts/conflict.gd"):
		check(false, "scripts/conflict.gd must implement the standalone conflict contract")
		finish()
		return
	Conflict = load("res://scripts/conflict.gd")
	if Conflict == null or not Conflict.can_instantiate():
		check(false, "Conflict script must parse and instantiate")
		finish()
		return
	test_start_and_orders()
	test_negotiated_settlement()
	test_war_progress_and_modifiers()
	test_enforcement_and_resolution()
	test_numerical_inputs_and_determinism()
	test_localized_messages()
	test_save_validation()
	test_invalid_owner_saves()
	finish()

func finish() -> void:
	print("CONFLICT TESTS: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

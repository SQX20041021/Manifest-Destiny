extends RefCounted

# Original, compressed weekly diplomatic-play & war resolution model.
const NEGOTIATION_WEEKS = 4
const DIPLOMATIC_POWER_RATIO = 2.0
const ENFORCEMENT_OCCUPATION = 75.0
const REQUIRED_HELD_WEEKS = 2
const WHITE_PEACE_WEEK = 12
const MAX_FORCE = 1000000.0
const MAX_CASUALTIES = 1000000000000.0
const MAX_WEEK = 1000000
const STANCES = {
	"defensive": {"power": 0.8, "advance": 0.75, "losses": 0.7},
	"balanced": {"power": 1.0, "advance": 1.0, "losses": 1.0},
	"offensive": {"power": 1.25, "advance": 1.15, "losses": 1.35}
}
const STATE_KEYS = [
	"phase", "player", "target", "goal_region", "week", "mobilized",
	"own_support", "enemy_support", "occupation", "goal_enforced",
	"casualties", "enemy_casualties", "blockade", "stance", "last_message", "held_weeks",
	"escalation_phase", "maneuvers", "mobilizing_days"
]
const OPTIONAL_STATE_KEYS = ["war_name", "civil_war"]

var state: Dictionary = {}
var last_error: String = ""
var country_names: Dictionary = {}
var region_names: Dictionary = {}

func set_display_names(countries: Dictionary, regions: Dictionary = {}) -> void:
	country_names = {}
	for cid in countries.keys():
		var info = countries[cid]
		if info is Dictionary:
			country_names[str(cid)] = str(info.get("name", cid))
		elif typeof(info) == TYPE_STRING:
			country_names[str(cid)] = str(info)
	if not regions.is_empty():
		region_names = {}
		for rid in regions.keys():
			var rinfo = regions[rid]
			if rinfo is Dictionary:
				region_names[str(rid)] = str(rinfo.get("name", rid))
			elif typeof(rinfo) == TYPE_STRING:
				region_names[str(rid)] = str(rinfo)

func _cname(cid: String) -> String:
	var n: String = str(country_names.get(cid, ""))
	return n if n != "" else cid

func _rname(rid: String) -> String:
	var n: String = str(region_names.get(rid, ""))
	return n if n != "" else rid

func reset() -> void:
	state = {}
	last_error = ""

func start_play(player: String, target: String, goal_region: String, owners: Dictionary, countries: Dictionary, _relations: Dictionary, regions_meta: Dictionary = {}) -> bool:
	last_error = ""
	if not state.is_empty():
		return _reject("已有进行中的外交博弈。")
	if player == target or not countries.has(player) or not countries.has(target):
		return _reject("外交博弈必须针对另一个已知国家。")
	if bool(countries[target].get("decentralized", false)):
		return _reject("松散部落不属于主权外交体系，请通过殖民开拓而非外交博弈兼并。")
	if not owners.has(goal_region) or owners[goal_region] != target:
		return _reject("战争目标必须是目标国家当前拥有的地区。")
	set_display_names(countries, regions_meta)
	state = {
		"phase": "negotiation", "player": player, "target": target, "goal_region": goal_region,
		"week": 0, "mobilized": false, "own_support": 100.0, "enemy_support": 100.0,
		"occupation": 0.0, "goal_enforced": false, "casualties": 0.0, "enemy_casualties": 0.0,
		"blockade": false, "stance": "balanced", "held_weeks": 0,
		"escalation_phase": "opening", "maneuvers": 100.0, "mobilizing_days": 0.0,
		"last_message": "%s就%s向%s发起外交博弈；双方有四周时间谈判。" % [_cname(player), _rname(goal_region), _cname(target)]
	}
	return true

func mobilize() -> bool:
	last_error = ""
	if not _operational():
		return _reject("只有谈判或战争期间可以动员。")
	if not state.mobilized:
		state.mobilized = true
		state.mobilizing_days = 14.0
		state.last_message = "军队开始动员；动员耗时约14天，从本周起支付额外军费。"
	return true

func set_stance(stance: String) -> bool:
	last_error = ""
	if not _operational():
		return _reject("只有谈判或战争期间可以调整作战姿态。")
	if not STANCES.has(stance):
		return _reject("作战姿态必须是防御、均衡或进攻。")
	if state.stance != stance:
		state.stance = stance
		var labels = {"defensive": "防御", "balanced": "均衡", "offensive": "进攻"}
		state.last_message = "作战姿态调整为%s。" % labels[stance]
	return true

func set_blockade(enabled: bool) -> bool:
	last_error = ""
	# 开启封锁只在谈判/战争阶段允许；停止封锁在博弈存续期间（含 settlement）始终合法。
	if enabled and not _operational():
		return _reject("只有谈判或战争期间可以部署海上封锁。")
	if state.is_empty():
		return _reject("没有进行中的冲突。")
	if state.blockade != enabled:
		state.blockade = enabled
		state.last_message = "舰队准备海上封锁；只有海军优势才能增加敌方战争压力。" if enabled else "舰队停止海上封锁。"
	return true

# 由 military_engine 上报的前线战斗伤亡（单位：人），与 tick() 的累计字段保持一致。
# 仅在战争阶段记账；非法输入忽略，累计值不超过存档校验上限。
func record_battle_casualties(own_losses: float, enemy_losses: float) -> void:
	if state.is_empty() or str(state.get("phase", "")) != "war":
		return
	if is_finite(own_losses) and own_losses > 0.0:
		state.casualties = minf(MAX_CASUALTIES, float(state.get("casualties", 0.0)) + own_losses)
	if is_finite(enemy_losses) and enemy_losses > 0.0:
		state.enemy_casualties = minf(MAX_CASUALTIES, float(state.get("enemy_casualties", 0.0)) + enemy_losses)

func concede(_owners: Dictionary) -> Dictionary:
	last_error = ""
	if state.is_empty():
		_reject("没有可以撤回的外交博弈。")
		return {"resolved": false, "kind": "concession", "message": last_error, "prestige": 0}
	# The demand is foreign territory: withdrawing never cedes a player region.
	var message = "撤回对%s的要求并结束冲突，威望降低5点；现有领土归属不变。" % _rname(state.goal_region)
	reset()
	return {"resolved": true, "kind": "concession", "message": message, "prestige": -5}

func tick(own_army: float, enemy_army: float, navy: float, enemy_navy: float, supply: float, cold: float, relation: float) -> Dictionary:
	last_error = ""
	var result = {"message": "", "ended": false, "prestige_delta": 0, "weekly_cost": 0.0}
	# A settlement pauses combat and deployment costs while awaiting player action.
	if not _operational():
		return result
	own_army = _bounded_input(own_army, 0.0, MAX_FORCE)
	enemy_army = _bounded_input(enemy_army, 0.0, MAX_FORCE)
	navy = _bounded_input(navy, 0.0, MAX_FORCE)
	enemy_navy = _bounded_input(enemy_navy, 0.0, MAX_FORCE)
	supply = _bounded_input(supply, 0.0, 1.0)
	cold = _bounded_input(cold, 0.0, 1.0)
	relation = _bounded_input(relation, -100.0, 100.0)
	# 只计封锁军费：动员的额外军饷已由市场引擎 _compute_budget 的 mil_total 增项收取，
	# 在此重复计费会导致双重扣款（army*30/35 两套口径并存）。
	result.weekly_cost = navy * 50.0 if state.blockade else 0.0
	state.week = int(state.week) + 1
	if state.mobilized and float(state.get("mobilizing_days", 0.0)) > 0.0:
		state.mobilizing_days = maxf(0.0, float(state.get("mobilizing_days", 0.0)) - 7.0)
	if state.phase == "negotiation":
		if state.week < 1:
			state.escalation_phase = "opening"
		elif state.week <= 2:
			state.escalation_phase = "maneuvering"
		else:
			state.escalation_phase = "countdown"
		if state.week >= NEGOTIATION_WEEKS:
			# Fleet projection can deter a war, even before an actual blockade begins.
			var own_projection = own_army + navy * 2.0
			var enemy_projection = enemy_army + enemy_navy * 2.0
			if relation >= 60.0 and own_projection >= maxf(enemy_projection, 1.0) * DIPLOMATIC_POWER_RATIO:
				state.phase = "settlement"
				state.escalation_phase = "settlement"
				state.occupation = 100.0
				_announce(result, "%s在外交压力下让步；请明确执行%s的领土要求。" % [_cname(state.target), _rname(state.goal_region)])
			else:
				state.phase = "war"
				state.escalation_phase = "war"
				_announce(result, "谈判破裂，战争爆发。" + ("军队已动员。" if state.mobilized else "军队尚未动员，战力严重不足。"))
		return result
	if state.phase == "war":
		state.escalation_phase = "war"
	elif state.phase == "settlement":
		state.escalation_phase = "settlement"
	if _resolve_exhaustion(result):
		return result

	var stance = STANCES[state.stance]
	var readiness = 0.15
	if state.mobilized:
		var mob_d: float = float(state.get("mobilizing_days", 0.0))
		if mob_d > 0.0:
			var mob_progress: float = clampf(1.0 - (mob_d / 14.0), 0.0, 1.0)
			readiness = lerpf(0.35, 1.0, mob_progress)
		else:
			readiness = 1.0
	var own_power = own_army * readiness * (0.25 + supply * 0.75) * (1.0 - cold * 0.4) * stance.power
	var enemy_power = enemy_army
	var total_power = maxf(own_power + enemy_power, 1.0)
	var advantage = (own_power - enemy_power) / total_power
	var old_occupation = float(state.occupation)
	var was_enforceable = can_enforce()
	if own_power > 0.0 or enemy_power > 0.0:
		# Equal forces advance slowly; a stronger defender can recover the goal.
		state.occupation = clampf(old_occupation + (6.0 + advantage * 20.0) * stance.advance, 0.0, 100.0)
	if state.occupation >= ENFORCEMENT_OCCUPATION:
		state.held_weeks = int(state.held_weeks) + 1
	else:
		state.held_weeks = 0

	# Losses use the same force units supplied by the caller, not copied armies.
	if enemy_power > 0.0:
		var losses = own_army * readiness * (0.01 + enemy_power / total_power * 0.015) * stance.losses
		losses *= 1.0 + (1.0 - supply) * 0.5 + cold * 0.3
		state.casualties = minf(MAX_CASUALTIES, state.casualties + losses)
	if own_power > 0.0:
		var enemy_losses = enemy_army * (0.01 + own_power / total_power * 0.015)
		state.enemy_casualties = minf(MAX_CASUALTIES, state.enemy_casualties + enemy_losses)
	var blockade_pressure = 0.0
	if state.blockade and navy > enemy_navy:
		blockade_pressure = 3.0 * (navy - enemy_navy) / maxf(navy, 1.0)
	# Unconditional attrition prevents stalemates; pressure never grants ownership.
	var own_pressure = 4.0 + maxf(-advantage, 0.0) * 6.0 + (1.0 - supply) * 2.0 + cold
	var enemy_pressure = 3.5 + maxf(advantage, 0.0) * 4.0 + state.occupation * 0.04 + blockade_pressure
	state.own_support = clampf(state.own_support - own_pressure, 0.0, 100.0)
	state.enemy_support = clampf(state.enemy_support - enemy_pressure, 0.0, 100.0)
	if _resolve_exhaustion(result):
		return result
	if can_enforce() and not was_enforceable:
		_announce(result, "%s的占领已巩固两周，可以在战争期间执行领土要求。" % _rname(state.goal_region))
	elif was_enforceable and not can_enforce():
		_announce(result, "敌军反攻使占领不足，暂时无法执行领土要求。")
	elif int(old_occupation / 25.0) != int(state.occupation / 25.0):
		_announce(result, "%s：%s的占领度达到%d%%。" % ["前线推进" if state.occupation > old_occupation else "敌军反攻", _rname(state.goal_region), int(state.occupation)])
	return result

func can_enforce() -> bool:
	if state.is_empty() or state.goal_enforced or state.occupation < ENFORCEMENT_OCCUPATION:
		return false
	return state.phase == "settlement" or (state.phase == "war" and state.held_weeks >= REQUIRED_HELD_WEEKS)

func enforce_goal(owners: Dictionary) -> Dictionary:
	last_error = ""
	if not can_enforce():
		_reject("领土要求尚未满足执行条件，或已经执行。")
		return {"success": false, "message": last_error, "prestige": 0}
	if not owners.has(state.goal_region) or owners[state.goal_region] != state.target:
		if state.phase == "settlement":
			# settlement 是博弈终局：目标地区已被第三方夺走时 enforce_goal 永远无法满足，
			# 而 peace() 在此阶段被拒绝——若不在此处收束，战争将死锁到己方支持耗尽被迫城下之盟。
			var stale_message = "%s的归属已变更，领土要求无法执行；双方白色和平，冲突结束。" % _rname(state.goal_region)
			reset()
			return {"success": true, "message": stale_message, "prestige": 0}
		_reject("目标地区的归属已改变，无法执行原有领土要求。")
		return {"success": false, "message": last_error, "prestige": 0}
	owners[state.goal_region] = state.player
	state.goal_enforced = true
	state.enemy_support = clampf(state.enemy_support - 20.0, 0.0, 100.0)
	var message = "%s的领土要求已执行，该地区归属%s；威望增加5点。" % [_rname(state.goal_region), _cname(state.player)]
	if state.phase == "settlement":
		message += "冲突结束。"
		reset()
	else:
		message += "战争仍在继续，可以选择议和。"
		state.last_message = message
	return {"success": true, "message": message, "prestige": 5}

func peace() -> Dictionary:
	last_error = ""
	if state.is_empty():
		_reject("没有可以结束的冲突。")
		return {"success": false, "message": last_error}
	if not state.goal_enforced and not (state.phase == "war" and state.week >= WHITE_PEACE_WEEK):
		_reject("执行领土要求后可以议和；否则需要等待战争博弈的第12周。")
		return {"success": false, "message": last_error}
	var message = "双方达成和平，冲突结束；现有领土归属不变。"
	reset()
	return {"success": true, "message": message}


# 战后和约条款：由战分（占领度+双方支持度差）决定割地/赔款/停战/ indemnity，
# 使"战斗结束→签订合约"成为有依据的正式环节，而非凭空收场。
func build_treaty() -> Dictionary:
	if state.is_empty():
		return {}
	var occ: float = float(state.get("occupation", 0.0))
	var own_s: float = float(state.get("own_support", 100.0))
	var en_s: float = float(state.get("enemy_support", 100.0))
	var war_score: float = clampf(occ * 0.7 + (own_s - en_s) * 0.3, 0.0, 100.0)
	var winning: bool = war_score >= 55.0 or en_s <= 0.0
	var cede: bool = winning and occ >= ENFORCEMENT_OCCUPATION * 0.8
	var reparations: float = clampf(war_score * 60.0, 0.0, 6000.0) if winning else 0.0
	var indemnity: float = clampf((30.0 - war_score) * 200.0, 0.0, 6000.0) if war_score < 30.0 else 0.0
	var truce: int = 26 + int(war_score * 0.3)
	return {
		"title": "《%s—%s和约》" % [_cname(str(state.player)), _cname(str(state.target))],
		"war_score": war_score,
		"winning": winning,
		"cede_goal": cede,
		"goal_region": str(state.get("goal_region", "")),
		"target": str(state.get("target", "")),
		"reparations": reparations,
		"indemnity": indemnity,
		"truce_weeks": truce,
	}


func valid_state(candidate, owners: Dictionary, countries: Dictionary) -> bool:
	last_error = ""
	if not candidate is Dictionary:
		return _reject("冲突存档必须是字典。")
	if candidate.is_empty():
		return true
	for key in candidate:
		if key not in STATE_KEYS and key not in OPTIONAL_STATE_KEYS:
			return _reject("冲突存档字段不完整或包含未知字段。")
	for key in STATE_KEYS:
		if not candidate.has(key):
			return _reject("冲突存档缺少字段：%s。" % key)
	for key in ["phase", "player", "target", "goal_region", "stance", "last_message", "escalation_phase"]:
		if typeof(candidate[key]) != TYPE_STRING:
			return _reject("冲突存档文本字段无效：%s。" % key)
	if candidate.has("war_name") and typeof(candidate.war_name) != TYPE_STRING:
		return _reject("战争名称字段无效。")
	if candidate.has("civil_war") and typeof(candidate.civil_war) != TYPE_BOOL:
		return _reject("内战标记字段无效。")
	if candidate.phase not in ["negotiation", "war", "settlement"] or not STANCES.has(candidate.stance):
		return _reject("冲突阶段或作战姿态无效。")
	if candidate.escalation_phase not in ["opening", "maneuvering", "countdown", "war", "settlement"]:
		return _reject("博弈阶段无效。")
	if candidate.player == candidate.target or not countries.has(candidate.player) or not countries.has(candidate.target):
		return _reject("冲突存档包含无效国家。")
	for key in ["mobilized", "blockade", "goal_enforced"]:
		if typeof(candidate[key]) != TYPE_BOOL:
			return _reject("冲突存档开关字段无效：%s。" % key)
	if not owners.has(candidate.goal_region):
		return _reject("冲突目标地区不存在。")
	var expected_owner = candidate.player if candidate.goal_enforced else candidate.target
	if typeof(owners[candidate.goal_region]) != TYPE_STRING or owners[candidate.goal_region] != expected_owner:
		return _reject("冲突目标的领土归属与存档不一致。")
	for key in ["own_support", "enemy_support", "occupation"]:
		if not _valid_number(candidate[key], 100.0):
			return _reject("冲突存档百分比无效：%s。" % key)
	for key in ["casualties", "enemy_casualties"]:
		if not _valid_number(candidate[key], MAX_CASUALTIES):
			return _reject("冲突存档伤亡无效：%s。" % key)
	for key in ["week", "held_weeks"]:
		if not _valid_number(candidate[key], MAX_WEEK) or float(candidate[key]) != floorf(float(candidate[key])):
			return _reject("冲突存档周数无效：%s。" % key)
	for key in ["maneuvers", "mobilizing_days"]:
		if not _valid_number(candidate[key], 10000.0):
			return _reject("冲突存档数值无效：%s。" % key)
	if candidate.held_weeks > maxf(0.0, maxf(float(NEGOTIATION_WEEKS), candidate.week) - NEGOTIATION_WEEKS):
		return _reject("占领巩固时间不能超过作战时间。")
	if candidate.occupation < ENFORCEMENT_OCCUPATION and candidate.held_weeks != 0:
		return _reject("占领不足时不能保留巩固周数。")
	if candidate.phase == "negotiation":
		if candidate.week >= NEGOTIATION_WEEKS or candidate.goal_enforced or candidate.occupation != 0 or candidate.held_weeks != 0:
			return _reject("谈判阶段不能包含作战或领土执行进度。")
		if candidate.casualties != 0 or candidate.enemy_casualties != 0 or candidate.own_support != 100 or candidate.enemy_support != 100:
			return _reject("谈判阶段不能包含战损。")
		if candidate.escalation_phase not in ["opening", "maneuvering", "countdown"]:
			return _reject("谈判阶段升级标识无效。")
	else:
		var min_war_week: float = 0.0 if bool(candidate.get("civil_war", false)) else float(NEGOTIATION_WEEKS)
		if candidate.week < min_war_week:
			return _reject("战争或停战不能早于谈判期限。")
		if candidate.goal_enforced and candidate.week < NEGOTIATION_WEEKS + REQUIRED_HELD_WEEKS:
			return _reject("战争领土要求不能早于占领巩固期限执行。")
		if candidate.phase == "settlement" and candidate.occupation < ENFORCEMENT_OCCUPATION:
			return _reject("停战必须允许执行领土要求。")
		if candidate.escalation_phase != candidate.phase:
			return _reject("非谈判阶段升级标识必须与冲突阶段一致。")
	set_display_names(countries)
	return true

func _operational() -> bool:
	return not state.is_empty() and state.phase in ["negotiation", "war"]

# 战争经济效果（封锁运力削减、军需涨价等）的判定：博弈已进入战斗或谈判阶段，
# 外交谈判期(negotiation)不计入。
func is_active() -> bool:
	return not state.is_empty() and state.phase in ["war", "settlement"]

func _reject(message: String) -> bool:
	last_error = message
	return false

func _announce(result: Dictionary, message: String) -> void:
	state.last_message = message
	result.message = message

func _resolve_exhaustion(result: Dictionary) -> bool:
	# Own exhaustion wins ties, preventing mutual collapse from granting a goal.
	if state.own_support <= 0.0:
		result.message = "本国战争支持耗尽，被迫结束战争；威望降低5点，现有领土归属不变。"
		result.ended = true
		result.prestige_delta = -5
		reset()
		return true
	if state.enemy_support <= 0.0:
		state.phase = "settlement"
		state.escalation_phase = "settlement"
		# Surrender supplies a treaty entitlement, not an automatic owner change.
		state.occupation = 100.0
		_announce(result, "敌方战争支持耗尽，同意停战。" + ("领土要求已执行，请确认和平。" if state.goal_enforced else "请明确执行领土要求。"))
		return true
	return false

func _bounded_input(value: float, minimum: float, maximum: float) -> float:
	return minimum if is_nan(value) else clampf(value, minimum, maximum)

func _valid_number(value, maximum: float) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(value)) and value >= 0 and value <= maximum

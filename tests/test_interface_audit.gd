extends SceneTree

const Main = preload("res://scripts/main.gd")
const Simulation = preload("res://scripts/simulation.gd")
const Data = preload("res://scripts/game_data.gd")
const CommonEvents = preload("res://scripts/data/common_events.gd")
const TopHUD = preload("res://scripts/interface/hud/top_hud.gd")
const Vic3Theme = preload("res://scripts/interface/core/ui_theme.gd")
const UITheme = preload("res://scripts/ui/theme.gd")
const Outliner = preload("res://scripts/ui/outliner.gd")
const CountryModals = preload("res://scripts/ui/country_state_modals.gd")

# Never delegate to SaveCodec: even a failing save-guard test cannot touch a real save.
class SaveRecorder:
	extends "res://scripts/simulation.gd"
	var saved_paths: Array[String] = []
	var saved_days: Array[int] = []
	var save_ok := true
	var settlements := 0
	var event_on_day := -1
	var treaty_on_day := -1

	func save_game(path: String = "user://campaign.json", skip_validation: bool = false) -> bool:
		saved_paths.append(path)
		saved_days.append(day)
		return save_ok
	func save_game_async(path: String = "user://autosave.json", skip_validation: bool = true) -> bool:
		saved_paths.append(path)
		saved_days.append(day)
		return save_ok

	func _settle_week() -> void:
		settlements += 1
		super._settle_week()

	func tick_day() -> bool:
		var settled := super.tick_day()
		# Inject blockers at the controller boundary, without replacing the real daily simulation.
		if day == event_on_day:
			active_event = _event_payload(CommonEvents.EVENTS[0])
		if day == treaty_on_day:
			pending_treaty = {"audit_pending": true}
		return settled

class ControllerRecorder:
	extends "res://scripts/main.gd"
	var settlement_hooks := 0
	var daily_calls := 0

	func _on_week_settled() -> void:
		settlement_hooks += 1
		super._on_week_settled()

	func _step_day(defer_ui: bool = false) -> bool:
		daily_calls += 1
		return super._step_day(defer_ui)

class DrawHost:
	extends Control
	var buttons: Array = []
	var focused_button := -1
	var draw_call: Callable
	var draw_count := 0

	func _draw() -> void:
		if draw_call.is_valid():
			draw_count += 1
			draw_call.call()

class CapturePrimitives:
	extends "res://scripts/ui/primitives.gd"
	var texts: Array[String] = []
	var ratios: Array[float] = []

	func text(content: String, pos: Vector2, font_size: int, color: Color = UITheme.TEXT, kind: String = "body", shadow: bool = false) -> void:
		texts.append(content)
		super.text(content, pos, font_size, color, kind, shadow)

	func bar(rect: Rect2, ratio: float, fill: Color, bg: Color = UITheme.INSET) -> void:
		ratios.append(ratio)
		super.bar(rect, ratio, fill, bg)

var failures: Array[String] = []
var checks := 0

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)

func _initialize() -> void:
	call_deferred("run")

func fresh_controller():
	var controller = ControllerRecorder.new()
	controller.sim = SaveRecorder.new()
	controller.sim.reset("USA")
	return controller

func test_save_guard() -> void:
	var controller = fresh_controller()
	var sim = controller.sim
	controller.modal = "country_select"
	controller.save_campaign()
	check(sim.saved_paths.is_empty(), "Save service rejects an unstarted campaign (calls=%d)" % sim.saved_paths.size())
	sim.saved_paths.clear()
	controller.prim = CapturePrimitives.new(controller, UITheme.new())
	var key := InputEventKey.new()
	key.keycode = KEY_F5
	key.pressed = true
	controller._input(key)
	check(sim.saved_paths.is_empty(), "Lobby F5 never reaches persistence (calls=%d)" % sim.saved_paths.size())
	controller.modal = ""
	controller.save_campaign()
	check(sim.saved_paths.is_empty(), "Save guard depends on campaign_started, not the current modal")
	sim.saved_paths.clear()
	controller.campaign_started = true
	controller._input(key)
	check(sim.saved_paths == ["user://campaign.json"], "Started campaign F5 saves exactly once through the existing service")
	check(controller.toast.begins_with("游戏已保存"), "Successful started save retains its notification")
	sim.save_ok = false
	sim.last_error = "audit save failure"
	controller.save_campaign()
	check(sim.saved_paths.size() == 2 and controller.toast == sim.last_error, "Started save failures remain visible")
	controller.free()

func test_week_stops_at_historical_event() -> void:
	var controller = fresh_controller()
	var sim = controller.sim
	sim.week = 7
	sim.day = 55
	controller.advance_week()
	check(not sim.active_event.is_empty(), "Real week-eight historical event is generated")
	check(sim.day == 56, "Week advance stops on the historical event day (day=%d, expected=56)" % sim.day)
	check(sim.week == 8 and sim.settlements == 1 and controller.settlement_hooks == 1, "Interrupted advance settles and notifies exactly once")
	check(controller.modal == "event" and controller.paused, "Historical event opens its blocking modal")
	controller.advance_week()
	check(sim.day == 56, "Unresolved event blocks another week advance")
	controller.free()

func test_week_blockers() -> void:
	for blocker in ["event", "treaty"]:
		var controller = fresh_controller()
		var sim = controller.sim
		if blocker == "event":
			sim.event_on_day = 2
		else:
			sim.treaty_on_day = 2
		controller.advance_week()
		check(sim.day == 2, "%s arising between settlements stops the same week advance (day=%d)" % [blocker, sim.day])
		check(sim.settlements == 0 and controller.settlement_hooks == 0, "%s interruption does not invent a weekly settlement" % blocker)
		if blocker == "treaty":
			check(controller.modal == "war_treaty", "Daily path opens a newly pending treaty")
		controller.free()
	for blocker in ["event", "treaty", "menu"]:
		var controller = fresh_controller()
		var sim = controller.sim
		if blocker == "event":
			sim.active_event = sim._event_payload(CommonEvents.EVENTS[0])
		elif blocker == "treaty":
			sim.pending_treaty = {"audit_pending": true}
		else:
			controller.modal = "menu"
		controller._step_week()
		check(sim.day == 0 and controller.daily_calls == 0, "Existing %s blocks even the internal weekly entry" % blocker)
		controller.free()

func test_unblocked_week_and_autosave() -> void:
	for allowed_modal in ["", "country_overview", "state_overview"]:
		var controller = fresh_controller()
		var sim = controller.sim
		sim.day = 2
		controller.modal = allowed_modal
		controller.advance_week()
		check(not controller.campaign_started and sim.day == 9, "Unstarted controller still advances seven days with nonblocking modal '%s'" % allowed_modal)
		check(controller.daily_calls == 7, "Weekly entry uses seven controller daily steps for '%s'" % allowed_modal)
		check(sim.week == 1 and sim.settlements == 1 and controller.settlement_hooks == 1, "Seven days settle exactly one week for '%s'" % allowed_modal)
		controller.free()
	for interrupt in [false, true]:
		var controller = fresh_controller()
		var sim = controller.sim
		sim.week = 12
		sim.day = 90
		if interrupt:
			sim.event_on_day = 91
		controller.advance_week()
		check(sim.day == (91 if interrupt else 97), "Quarterly advance stops only for an event (interrupt=%s, day=%d)" % [interrupt, sim.day])
		check(sim.saved_paths == ["user://autosave.json"] and sim.saved_days == [91], "Autosave occurs once on settlement day, even if interrupted (interrupt=%s, save_days=%s)" % [interrupt, sim.saved_days])
		check(sim.settlements == 1 and controller.settlement_hooks == 1, "Quarterly settlement hook is not duplicated (interrupt=%s)" % interrupt)
		controller.free()

func render(host: DrawHost, prim: CapturePrimitives, callback: Callable) -> void:
	prim.texts.clear()
	prim.ratios.clear()
	host.buttons.clear()
	var before := host.draw_count
	host.draw_call = callback
	host.queue_redraw()
	for _i in range(8):
		await process_frame
		if host.draw_count > before:
			break
	host.draw_call = Callable()
	check(host.draw_count > before, "UI render callback executes in a real CanvasItem draw cycle")

func test_rendered_research(host: DrawHost, prim: CapturePrimitives, theme: UITheme) -> void:
	var sim = Simulation.new()
	sim.reset("USA")
	var outliner = Outliner.new()
	for tech in ["mechanization", "electricity"]:
		sim.research = tech
		var cost: float = sim.tech_effective_cost(tech)
		if tech == "electricity":
			check(cost > float(Data.TECHS[tech].cost), "Future-tech fixture includes the effective ahead-of-time cost")
		for sample in [[0.25, 0.25, "25%"], [-0.1, 0.0, "0%"], [1.4, 1.0, "100%"]]:
			sim.research_progress = cost * float(sample[0])
			await render(host, prim, func(): outliner._draw_processes_card(prim, theme, sim, Rect2(0, 0, 320, 252)))
			check(prim.texts.has(str(sample[2])), "Research %s displays %s at input ratio %s (texts=%s)" % [tech, sample[2], sample[0], prim.texts])
			check(prim.ratios.size() == 1 and is_equal_approx(prim.ratios[0], float(sample[1])), "Research %s bar receives clamped effective-cost ratio %s (ratios=%s)" % [tech, sample[1], prim.ratios])
	sim.research = ""
	await render(host, prim, func(): outliner._draw_processes_card(prim, theme, sim, Rect2(0, 0, 320, 252)))
	check(prim.texts.has("未指定研发科技") and prim.ratios.is_empty(), "Idle research retains its existing empty state")

func test_rendered_army_summary(host: DrawHost, prim: CapturePrimitives, theme: UITheme) -> void:
	var sim = Simulation.new()
	sim.reset("USA")
	var army: Dictionary = sim.armies[0].duplicate(true)
	army["name"] = "审计混编军团"
	army["state"] = "STATE_NEW_YORK"
	army["units"] = {"infantry": 7, "artillery": 3, "cavalry": 2}
	# Stale legacy keys must not override the actual formation schema.
	army["region"] = "STATE_TEXAS"
	army["bats"] = 999
	sim.armies = [army]
	var regs: Array[Dictionary] = []
	await render(host, prim, func(): CountryModals._draw_country_military_tab(prim, theme, sim, sim.player, sim.countries[sim.player], true, false, regs, Rect2(0, 0, 900, 450)))
	var row := ""
	for text in prim.texts:
		if text.begins_with("审计混编军团 ·"):
			row = text
	check(row.contains("驻地: %s" % sim.regions_meta["STATE_NEW_YORK"].name), "Army summary reads the real state name (row=%s)" % row)
	check(row.contains("规模 12 营"), "Army summary totals infantry, artillery and cavalry instead of legacy bats (row=%s)" % row)
	army["state"] = "audit_unknown_state"
	army["units"] = {"infantry": 4}
	await render(host, prim, func(): CountryModals._draw_country_military_tab(prim, theme, sim, sim.player, sim.countries[sim.player], true, false, regs, Rect2(0, 0, 900, 450)))
	row = ""
	for text in prim.texts:
		if text.begins_with("审计混编军团 ·"):
			row = text
	check(row.contains("驻地: audit_unknown_state"), "Unknown station falls back to the state ID (row=%s)" % row)
	check(row.contains("规模 4 营"), "Army summary supports missing optional unit types (row=%s)" % row)

func test_center_pause_banner() -> void:
	var controller = fresh_controller()
	controller.campaign_started = true
	controller.modal = ""
	controller.paused = true
	var vt := Vic3Theme.new()
	var hud := TopHUD.new(null, controller, vt, null)
	root.add_child(hud)
	hud.refresh(true)
	check(hud.pause_banner != null, "TopHUD mounts the center Victoria 3 pause medallion banner")
	check(hud.pause_banner.banner_text == "已暂停", "Center pause medallion displays '已暂停'")
	check(hud.pause_banner.visible, "Center pause medallion is visible when campaign is paused with no modal")
	var cx: float = hud.pause_banner.position.x + hud.pause_banner.size.x * 0.5
	check(absf(cx - hud.get_viewport_rect().size.x * 0.5) < 4.0, "Center pause medallion is horizontally centered on viewport (cx=%.1f)" % cx)
	controller.paused = false
	hud.refresh(true)
	check(not hud.pause_banner.visible, "Center pause medallion hides cleanly when unpaused")
	controller.paused = true
	controller.modal = "event"
	hud.refresh(true)
	check(not hud.pause_banner.visible, "Center pause medallion hides cleanly while a fullscreen/blocking modal is open")
	hud.free()
	controller.free()

func run() -> void:
	print("INTERFACE AUDIT ENGINE: ", Engine.get_version_info().string)
	test_save_guard()
	test_week_stops_at_historical_event()
	test_week_blockers()
	test_unblocked_week_and_autosave()
	test_center_pause_banner()
	var host := DrawHost.new()
	host.size = Vector2(1000, 600)
	root.add_child(host)
	var theme := UITheme.new()
	var prim := CapturePrimitives.new(host, theme)
	await test_rendered_research(host, prim, theme)
	await test_rendered_army_summary(host, prim, theme)
	host.free()
	print("INTERFACE AUDIT: %d checks, %d failures" % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

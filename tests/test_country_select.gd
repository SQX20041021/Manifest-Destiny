extends SceneTree
## TDD: 开局选国改为「地图点选 + 紧凑确认面板」。
## 验证：面板随 preview_country 刷新、开始按钮调用 start_country、无列表按钮残留、
##       地图不被全屏遮罩挡住（可点选）、Esc/close_modal 不可绕过开局。

var game
var failures: Array[String] = []
var checks := 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("run")


func frame() -> void:
	await process_frame
	await process_frame
	# headless _dummy 渲染服务器不发 frame_post_draw，仅真实渲染时等待。
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func buttons_with(action: String) -> Array:
	var out: Array = []
	for b in game.buttons:
		if str(b.get("action", "")) == action:
			out.append(b)
	return out


func screenshot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.queue_redraw()
	await frame()
	await frame()
	root.get_texture().get_image().save_png("res://build/screenshots/" + name + ".png")


func run() -> void:
	root.title = "Manifest Destiny - Country Select Verification"
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()
	await frame()
	check(game.modal == "country_select" and not game.campaign_started, "Launches into map country selection")
	check(game.atlas.selected_id == "" and game.atlas.selected_country == game.preview_country, "Country select highlights whole country (%s) with no single-state selection (%s)" % [game.atlas.selected_country, game.atlas.selected_id])

	# 1. 无列表按钮残留（分页 / 大洲筛选 / 列表预览点选全部移除）。
	for act in ["set_country_filter", "set_country_page", "select_country_preview"]:
		check(buttons_with(act).is_empty(), "No legacy list action remains: %s" % act)

	# 2. 地图区域不被任何模态按钮覆盖（全屏遮罩已移除，左键可直达地图选国）。
	var view := Vector2(1600.0, 1000.0)
	var probe := Vector2(view.x * 0.42, view.y * 0.45)
	var covered := false
	for b in game.buttons:
		if (b.rect as Rect2).has_point(probe):
			covered = true
	check(not covered, "Map probe point is free of modal buttons (map click-through)")

	# 3. 紧凑确认面板：存在 start_country 按钮且跟随 preview_country；面板不遮挡地图中心。
	var sb: Array = buttons_with("start_country")
	check(sb.size() == 1 and str(sb[0].args[0]) == game.preview_country, "Single start button targets preview_country (%s)" % game.preview_country)
	var panel_ok := false
	if game.has_meta("_country_pick_panel"):
		var p = game.get_meta("_country_pick_panel")
		if p is Dictionary:
			var pr: Rect2 = p.get("rect", Rect2())
			panel_ok = str(p.get("cid", "")) == game.preview_country and pr.size.x <= 420.0 and not pr.has_point(probe)
	check(panel_ok, "Compact pick panel meta tracks preview and stays off map center")

	# 4. 面板随 preview_country 变化刷新。
	game.preview_country = "CHI"
	game._queue_ui_redraw()
	await frame()
	sb = buttons_with("start_country")
	check(sb.size() == 1 and str(sb[0].args[0]) == "CHI", "Panel refreshes start button to CHI after preview change")
	var refreshed := false
	if game.has_meta("_country_pick_panel"):
		var p2 = game.get_meta("_country_pick_panel")
		refreshed = p2 is Dictionary and str(p2.get("cid", "")) == "CHI"
	check(refreshed, "Panel meta refreshes to CHI")

	# 5. Esc 与 close_modal 均不可绕过开局；除开始按钮外无关闭路径。
	var ev := InputEventKey.new()
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	game._input(ev)
	await frame()
	check(game.modal == "country_select" and not game.campaign_started, "Esc cannot bypass opening country selection")
	game.close_modal()
	check(game.modal == "country_select" and not game.campaign_started, "close_modal cannot bypass opening country selection")
	check(buttons_with("close_modal").is_empty(), "No close button before campaign start")

	# 6. 松散部落预览不可开局（主代理已过滤地图点击，面板兜底）。
	var dec_id := ""
	for cid in game.sim.countries:
		if bool(game.sim.countries[cid].get("decentralized", false)):
			dec_id = str(cid)
			break
	if dec_id != "":
		game.preview_country = dec_id
		game._queue_ui_redraw()
		await frame()
		var dec_start := false
		for b in buttons_with("start_country"):
			if str(b.args[0]) == dec_id and bool(b.get("enabled", true)):
				dec_start = true
		check(not dec_start, "Decentralized preview cannot start a campaign")
		game.preview_country = "CHI"
		game._queue_ui_redraw()
		await frame()

	# 可视验证截图（非 headless 运行时保存）。
	await screenshot("audit-country-select")

	# 7. 点击「开始战役」按钮（走真实回调）开启战役。
	sb = buttons_with("start_country")
	check(not sb.is_empty(), "Start button present before dispatch")
	if sb.size() > 0:
		var cb: Callable = sb[0].get("callback", Callable())
		check(cb.is_valid(), "Start button has valid dispatch callback")
		if cb.is_valid():
			cb.call()
			await frame()
			check(game.campaign_started and game.sim.player == "CHI" and game.modal == "", "Start button begins campaign as CHI")
			check(game.atlas.selected_id == "" and game.atlas.selected_country == "", "Campaign start begins with NO selected state or country ('%s' / '%s')" % [game.atlas.selected_id, game.atlas.selected_country])

	# 8. 战役中再开选国（换国）保留关闭路径，且仍是地图点选模式 + 整国高亮。
	game.open_modal("country_select")
	await frame()
	check(not buttons_with("close_modal").is_empty(), "Post-campaign switch panel offers close path")
	check(buttons_with("set_country_filter").is_empty(), "Post-campaign switch also has no legacy list")
	check(game.atlas.selected_id == "" and game.atlas.selected_country == game.preview_country, "Reopening country select highlights preview country cleanly")
	game.close_modal()
	await frame()
	check(game.modal == "", "Post-campaign close works")
	check(game.atlas.selected_country == "", "Closing country select clears selected_country highlight")

	print("country_select checks: %d, failures: %d" % [checks, failures.size()])
	if failures.is_empty():
		print("ALL PASS")
	quit(0 if failures.is_empty() else 1)
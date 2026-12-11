extends SceneTree
## 五档倍速仪表盘 HUD 测试：
## 1) 5 个档位命中区注册进 main.buttons，点击各自 set_speed 正确（暂停中点击不解除暂停）
## 2) 指针/高亮随 sim_speed 指向对应档位
## 3) 暂停时指针归零（脱离刻度）且整体灰显
## 4) 命中区域互不重叠，且不与暂停/单步按钮重叠
## 5) 键盘焦点 + Enter 可激活档位按钮
## 非 headless 运行时额外保存可视截图 build/screenshots/audit-speed-gauge.png

const UITheme = preload("res://scripts/ui/theme.gd")
const HUDScript = preload("res://scripts/ui/hud.gd")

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


func redraw() -> void:
	game.prim.hover_pos = Vector2(-9999.0, -9999.0)
	game._queue_ui_redraw()
	await frame()


func hud_buttons() -> Array:
	return game._layer_buttons.get("hud", [])


func buttons_with_action(action: String) -> Array:
	var out: Array = []
	for b in hud_buttons():
		if str(b.get("action", "")) == action:
			out.append(b)
	return out


func gear_button(n: int) -> Dictionary:
	for b in buttons_with_action("set_speed"):
		var args: Array = b.get("args", [])
		if args.size() == 1 and int(args[0]) == n:
			return b
	return {}


func click(pos: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	game._input(ev)
	var rel := InputEventMouseButton.new()
	rel.button_index = MOUSE_BUTTON_LEFT
	rel.pressed = false
	rel.position = pos
	rel.global_position = pos
	game._input(rel)


func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)


func chroma(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))


func value_of(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b))


func angle_diff(a: float, b: float) -> float:
	return absf(wrapf(a - b, -PI, PI))


func gauge_state() -> Dictionary:
	if "last_gauge_state" in game.prim:
		return game.prim.last_gauge_state
	return {}


func run() -> void:
	root.title = "Manifest Destiny - Speed Gauge Audit"
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()
	game.start_country("USA")
	await frame()
	game.opening_brief_dismissed = true
	# 冻结时间推进：审计只验证 UI 档位/指针，避免高速档下随机事件弹窗干扰点击。
	Engine.time_scale = 0.0
	await redraw()
	check(game.campaign_started and game.modal == "", "Campaign started for gauge audit")

	# --- 1) 五档命中区注册 ---
	var gears := buttons_with_action("set_speed")
	check(gears.size() == 5, "HUD registers exactly 5 speed gauge sectors (got %d)" % gears.size())
	var rects: Array = []
	for n in range(1, 6):
		var gb := gear_button(n)
		check(not gb.is_empty(), "Gear %d (%.0f×) has a registered hit region" % [n, float(game.SPEED_MULTIPLIERS[n - 1])])
		if not gb.is_empty():
			rects.append(gb.rect)
			check(str(gb.get("tip", "")) != "", "Gear %d carries a tooltip" % n)
	var cap: Rect2 = HUDScript.clock_rect(1600.0)
	for r in rects:
		check(cap.encloses(r), "Gear hit region stays inside clock capsule")

	# --- 2) 暂停中逐档点击：set_speed 正确且不解除暂停 ---
	check(game.paused, "Game is paused before gear clicks")
	for n in range(1, 6):
		var gb := gear_button(n)
		if gb.is_empty():
			check(false, "Cannot click missing gear %d" % n)
			continue
		click((gb.rect as Rect2).get_center())
		await redraw()
		check(game.sim_speed == n, "Clicking gear %d sets sim_speed=%d (got %d)" % [n, n, game.sim_speed])
		check(is_equal_approx(game.speed_multiplier(), float(game.SPEED_MULTIPLIERS[n - 1])), "Gear %d multiplier is %.0f×" % [n, float(game.SPEED_MULTIPLIERS[n - 1])])
		check(game.paused and game.speed == 0, "Clicking gear %d while paused never unpauses" % n)

	# --- 3) 运行中点击 + 指针/高亮跟随 ---
	game.toggle_pause()
	await redraw()
	check(not game.paused, "Play medallion unpauses")
	var g3 := gear_button(3)
	if not g3.is_empty():
		click((g3.rect as Rect2).get_center())
		await redraw()
		check(game.sim_speed == 3 and game.speed == 3 and is_equal_approx(game.speed_multiplier(), 3.0), "Running click on gear 3 flows at 3×")
	else:
		check(false, "Cannot click missing gear 3 while running")

	var has_state := not gauge_state().is_empty()
	check(has_state, "Gauge exposes V3 speed-bar state for verification")
	if has_state:
		for n in [1, 5, 3]:
			game.set_speed(n)
			await redraw()
			var st := gauge_state()
			check(int(st.get("active_idx", -1)) == n - 1, "Gauge active idx follows sim_speed=%d" % n)
			check(int(st.get("lit_count", -1)) == n, "Running speed %d illuminates exactly %d bars" % [n, n])
			var hr: Array = st.get("hit_rects", [])
			if hr.size() == 5:
				var cols: Array = st.get("label_colors", [])
				var bcols: Array = st.get("bar_colors", [])
				if cols.size() == 5 and bcols.size() == 5:
					var ok := true
					for j in range(5):
						if j != n - 1 and value_of(cols[j]) >= value_of(cols[n - 1]):
							ok = false
					check(ok, "Gear %d label highlighted brighter than other gears" % n)
					check(chroma(bcols[n - 1]) > 0.12, "Running highlight uses warm brass/amber accent, not gray")
			else:
				check(false, "Gauge state lists 5 hit rects")

		# --- 4) 暂停：全部条灰显休眠 ---
		game.set_speed(4)
		game.toggle_pause()
		await redraw()
		check(game.paused and game.sim_speed == 4, "Paused with preset 4 retained")
		var st := gauge_state()
		check(int(st.get("lit_count", -1)) == 0, "Paused gauge has 0 lit speed bars")
		var all_bars_gray := true
		for bc in st.get("bar_colors", []):
			if chroma(bc) >= 0.12:
				all_bars_gray = false
		check(all_bars_gray, "Paused speed bars are all grayed out")
		var all_gray := true
		for c in st.get("label_colors", []):
			if chroma(c) >= 0.12:
				all_gray = false
		check(all_gray, "Paused gauge labels are all grayed out")

	# --- 4b) 数字键 1-5 切倍速 + 方向键平移地图 ---
	key(KEY_2)
	await redraw()
	check(game.sim_speed == 2 and is_equal_approx(game.speed_multiplier(), 2.0), "KEY_2 sets sim_speed=2 (2×)")
	key(KEY_5)
	await redraw()
	check(game.sim_speed == 5 and is_equal_approx(game.speed_multiplier(), 5.0), "KEY_5 sets sim_speed=5 (5×)")
	var pan_before: Vector2 = game.atlas.pan
	key(KEY_RIGHT)
	await redraw()
	check(game.atlas.pan.x < pan_before.x - 10.0, "KEY_RIGHT pans map east (%.1f -> %.1f)" % [pan_before.x, game.atlas.pan.x])
	var pan_y_before: float = game.atlas.pan.y
	key(KEY_DOWN)
	await redraw()
	check(game.atlas.pan.y < pan_y_before - 10.0, "KEY_DOWN pans map south (%.1f -> %.1f)" % [pan_y_before, game.atlas.pan.y])

	# --- 5) 命中区不重叠（档位之间 + 与暂停/单步按钮） ---
	var others: Array = []
	for act in ["toggle_pause", "advance_day", "advance_week"]:
		for b in buttons_with_action(act):
			others.append(b.rect)
	var overlap := 0
	for i in range(rects.size()):
		for j in range(i + 1, rects.size()):
			if (rects[i] as Rect2).intersects(rects[j]):
				overlap += 1
	check(overlap == 0, "Gauge sector hit regions do not overlap each other (overlap=%d)" % overlap)
	var cross := 0
	for r in rects:
		for o in others:
			if (r as Rect2).intersects(o):
				cross += 1
	check(cross == 0, "Gauge sectors do not overlap pause/step buttons (overlap=%d)" % cross)
	check(buttons_with_action("toggle_pause").size() == 1, "Independent pause/play medallion retained")

	# --- 6) 键盘焦点 + Enter 激活档位 ---
	await redraw()
	var focus_idx := -1
	for i in range(game.buttons.size()):
		var b: Dictionary = game.buttons[i]
		if str(b.get("action", "")) == "set_speed":
			var args: Array = b.get("args", [])
			if args.size() == 1 and int(args[0]) == 4:
				focus_idx = i
	check(focus_idx >= 0, "Gear 4 reachable in main.buttons for keyboard focus")
	if focus_idx >= 0:
		game.focused_button = focus_idx
		key(KEY_ENTER)
		await redraw()
		check(game.sim_speed == 4, "Enter on focused gear 4 sets sim_speed=4 (got %d)" % game.sim_speed)

	# --- 7) 暂停圆盘点击切换 ---
	var pb := buttons_with_action("toggle_pause")
	if not pb.is_empty():
		var was_paused: bool = game.paused
		click((pb[0].rect as Rect2).get_center())
		await redraw()
		check(game.paused != was_paused, "Pause medallion click toggles pause")

	# --- 截图（仅非 headless） ---
	if DisplayServer.get_name() != "headless":
		game.set_speed(4)
		if not game.paused:
			game.toggle_pause()
		await redraw()
		await frame()
		root.get_texture().get_image().save_png("res://build/screenshots/audit-speed-gauge-paused.png")
		game.set_speed(3)
		if game.paused:
			game.toggle_pause()
		await redraw()
		await frame()
		var img := root.get_texture().get_image()
		img.save_png("res://build/screenshots/audit-speed-gauge.png")
		print("SCREENSHOT: build/screenshots/audit-speed-gauge.png")

	print("SPEED GAUGE TESTS: %d checks, %d failures" % [checks, failures.size()])
	Engine.time_scale = 1.0
	quit(0 if failures.is_empty() else 1)
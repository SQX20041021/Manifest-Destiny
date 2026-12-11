extends SceneTree

var game
var failures: Array[String] = []
var checks: int = 0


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


func press_space() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_SPACE
	event.physical_keycode = KEY_SPACE
	event.unicode = 32
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	Input.flush_buffered_events()
	await frame()


func run() -> void:
	root.title = "Manifest Destiny - Space Pause Verification"
	root.size = Vector2i(1600, 1000)
	game = load("res://main.tscn").instantiate()
	root.add_child(game)
	await frame()
	game.start_country("USA")
	await frame()

	game.toggle_pause()
	await press_space()
	check(game.paused and game.speed == 0, "Space pauses a running game through real GUI input")
	await press_space()
	check(not game.paused and game.speed == game.sim_speed, "Space resumes a paused game through real GUI input")

	var pause_button: Button = game.ui_v2.top_hud.pause_btn
	pause_button.grab_focus()
	await frame()
	check(root.gui_get_focus_owner() == pause_button, "Pause HUD button owns keyboard focus")
	await press_space()
	check(game.paused and game.speed == 0, "Space pauses exactly once even while the pause HUD button owns focus")
	game.paused = true
	game.speed = 0
	pause_button.grab_focus()
	await frame()
	check(root.gui_get_focus_owner() == pause_button, "Pause HUD button retains focus for resume")
	await press_space()
	check(not game.paused and game.speed == game.sim_speed, "Space resumes exactly once while the pause HUD button owns focus")

	game.paused = true
	game.speed = 0
	var search_input := LineEdit.new()
	game.add_child(search_input)
	search_input.grab_focus()
	await frame()
	await press_space()
	check(game.paused and search_input.text == " ", "Space remains editable text while a LineEdit owns focus")

	print("Space pause verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

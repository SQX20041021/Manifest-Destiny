extends SceneTree

const Simulation = preload("res://scripts/simulation.gd")
const SaveCodec = preload("res://scripts/sim/save_codec.gd")

var failures: Array[String] = []
var checks: int = 0


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)
		print("FAIL: ", message)


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	var brz := Simulation.new()
	brz.reset("BRZ")
	check(not brz.conflict.state.is_empty(), "Brazil starts with its historical civil war")
	check(brz.conflict.valid_state(brz.conflict.state, brz.owners, brz.countries), "Historical civil-war state with extended fields is valid for saving")

	var invalid_path: String = "user://manifest-missing-dir-9f31c2/save.json"
	var accepted: bool = brz.save_game_async(invalid_path)
	SaveCodec.flush_async_save()
	check(not accepted, "Async save rejects a missing parent directory instead of reporting success")

	var valid_path: String = "user://manifest-bugfix-async-save.json"
	var valid_accepted: bool = brz.save_game_async(valid_path)
	SaveCodec.flush_async_save()
	check(valid_accepted and FileAccess.file_exists(valid_path) and SaveCodec._async_last_error == "", "Async save accepts an existing user directory and writes the campaign")
	DirAccess.remove_absolute(valid_path)

	var directory_target: String = "user://manifest-async-target-dir"
	DirAccess.remove_absolute(directory_target)
	DirAccess.make_dir_absolute(directory_target)
	var keep_file := FileAccess.open(directory_target + "/keep.txt", FileAccess.WRITE)
	keep_file.store_string("keep")
	keep_file.close()
	var rename_accepted: bool = brz.save_game_async(directory_target)
	SaveCodec.flush_async_save()
	check(rename_accepted and SaveCodec._async_last_error != "" and not FileAccess.file_exists(directory_target + ".tmp"), "Async rename failure is reported and leaves no partial temporary save (accepted=%s error=%s tmp=%s)" % [rename_accepted, SaveCodec._async_last_error, FileAccess.file_exists(directory_target + ".tmp")])
	DirAccess.remove_absolute(directory_target + "/keep.txt")
	DirAccess.remove_absolute(directory_target)

	print("Conflict and save-write regression verification: %d checks, %d failures." % [checks, failures.size()])
	quit(0 if failures.is_empty() else 1)

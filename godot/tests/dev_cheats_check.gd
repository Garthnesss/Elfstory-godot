extends SceneTree
## Drives the real Main scene through the dev console: unlock, currency, god and reset_progress
## reach the Rust session. Never touches the player's saves.

const SCRATCH := "user://dev_cheats_check"

var _fails := 0


func _initialize() -> void:
	var main: Node = (load("res://Main.tscn") as PackedScene).instantiate()
	main.set("saving_enabled", false)
	main.set("save_dir_override", ProjectSettings.globalize_path(SCRATCH + "/saves"))
	root.add_child(main)
	await process_frame
	var console: Node = root.get_node_or_null("DevConsole")
	var session: Object = main.get("session")
	if console == null or session == null:
		push_error("DEV_CHEATS_FAIL: no console or session (GDExtension not built?)")
		quit(1)
		return
	_ok(_run(console, "unlock").contains("highspire") and _run(console, "unlock").contains("story"), "unlock lists the game's unlocks")
	_ok(_run(console, "unlock all").contains("unlocked 4"), "unlock all")
	_ok(_run(console, "unlock nope").contains("unknown: nope"), "unlock reports unknown ids")
	_ok(_run(console, "currency").contains("skill_points"), "currency lists gold, skill and attribute points")
	_run(console, "currency gold 4321")
	_ok(UiKit.as_int(_player(main)["gold"]) == 4321, "currency gold reaches the HUD state")
	_run(console, "currency all 7")
	_ok(UiKit.as_int(_player(main)["gold"]) == 7, "currency all sets every currency")
	_ok(_run(console, "currency gems 5").contains("unknown"), "unknown currency is refused")
	_ok(_run(console, "god on").contains("ON"), "god on")
	_run(console, "god off")
	# reset_progress: the hook moves the save folder aside (checked here without the scene reload).
	var saves := ProjectSettings.globalize_path(SCRATCH + "/saves")
	DirAccess.make_dir_recursive_absolute(saves)
	var f := FileAccess.open(saves.path_join("slot_1.json"), FileAccess.WRITE)
	f.store_string("{}")
	f.close()
	var backup := DevCheats.move_saves(saves, SCRATCH)
	_ok(backup != "" and FileAccess.file_exists(backup.path_join("saves/slot_1.json")) and not DirAccess.dir_exists_absolute(saves),
		"reset_progress moves the saves into a backup folder")
	_ok(DevCheats.move_saves(saves, SCRATCH) == "", "nothing to move is not an error")
	var hook: Callable = console.get("reset_progress_hook")
	_ok(hook.is_valid(), "reset_progress is wired")
	_clean(ProjectSettings.globalize_path(SCRATCH))
	print("DEV_CHEATS_OK" if _fails == 0 else "DEV_CHEATS_FAIL %d" % _fails)
	quit(0 if _fails == 0 else 1)


func _player(main: Node) -> Dictionary:
	main.call("refresh")
	return (main.get("state") as Dictionary)["player"] as Dictionary


func _run(console: Node, line: String) -> String:
	return str(console.call("run", line))


func _ok(cond: bool, what: String) -> void:
	print(("PASS " if cond else "FAIL ") + what)
	if not cond:
		_fails += 1


func _clean(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_clean(dir.path_join(sub))
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)

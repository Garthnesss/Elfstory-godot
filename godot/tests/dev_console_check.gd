extends SceneTree
## Headless checks for DevConsole and ErrorLog. Uses its own folders and removes them.

const DIR: String = "user://dev_console_check"

var _fails: int = 0
var _unlocked: PackedStringArray = []
var _money: Dictionary[String, int] = {}
## A game may wire its own hooks at startup; the check clears them while it runs and puts them back.
const HOOKS: PackedStringArray = ["reset_progress_hook", "unlockables_hook", "unlock_hook", "currencies_hook",
		"set_currency_hook"]


func _initialize() -> void:
	await process_frame
	var console: Node = root.get_node_or_null("DevConsole")
	var error_log: Node = root.get_node_or_null("ErrorLog")
	_check(console != null and error_log != null, "DevConsole and ErrorLog autoloads exist")
	if console == null or error_log == null:
		_finish()
		return
	_clean(DIR)
	var god_was: bool = console.get("god_mode") == true
	_check_commands(console)
	console.set("god_mode", god_was)
	var saved: Dictionary[String, Callable] = {}
	for hook: String in HOOKS:
		saved[hook] = console.get(hook)
		console.set(hook, Callable())
	_check_hooks(console)
	for hook: String in HOOKS:
		console.set(hook, saved[hook])
	_check_errors(console, error_log)
	_check_crash(error_log)
	_clean(DIR)
	_finish()


func _check_commands(console: Node) -> void:
	console.set("god_mode", false)
	var help: String = _run(console, "help")
	for command: String in ["reset_progress", "unlock", "currency", "god", "fps", "fps_cap", "vsync", "stats",
			"gc", "errors", "crashes", "report", "overlay"]:
		_check(help.contains(command), "help lists " + command)
	_check(_run(console, "nope").contains("unknown command"), "unknown command is reported")
	_check(_run(console, "god on").contains("ON") and str(console.get("god_mode")) == "true", "god on")
	_check(_run(console, "god").contains("off") and str(console.get("god_mode")) == "false", "god toggles off")
	_run(console, "fps_cap 30")
	_check(Engine.max_fps == 30, "fps_cap sets Engine.max_fps")
	_run(console, "fps_cap 0")
	_check(Engine.max_fps == 0, "fps_cap 0 removes the cap")
	_check(_run(console, "fps").contains("on") and _run(console, "fps").contains("off"), "fps counter toggles")
	_check(_run(console, "stats").contains("VRAM"), "stats reports memory, CPU and GPU")
	_check(_run(console, "gc").contains("orphan nodes"), "gc reports orphan nodes")
	_check(_run(console, "god on; god off").contains("ON\ngod mode off"), "; runs several commands")


func _check_hooks(console: Node) -> void:
	_check(_run(console, "unlock all").contains("unlock_hook"), "unlock without a hook says what to wire")
	_check(_run(console, "currency gold 5").contains("set_currency_hook"), "currency without a hook says so")
	console.set("unlockables_hook", func() -> PackedStringArray: return PackedStringArray(["a", "b"]))
	console.set("unlock_hook", func(id: String) -> bool:
		if id == "zzz":
			return false
		_unlocked.append(id)
		return true)
	console.set("currencies_hook", func() -> PackedStringArray: return PackedStringArray(["gold", "gems"]))
	console.set("set_currency_hook", func(currency: String, amount: int) -> bool:
		if currency != "gold" and currency != "gems":
			return false
		_money[currency] = amount
		return true)
	_check(_run(console, "unlock all").contains("unlocked 2") and _unlocked == PackedStringArray(["a", "b"]), "unlock all")
	_check(_run(console, "unlock zzz").contains("unknown: zzz"), "unlock reports unknown ids")
	_run(console, "currency all 50")
	_run(console, "currency gold 999")
	_check(_money.has("gold") and _money.has("gems") and _money["gold"] == 999 and _money["gems"] == 50, "currency sets one and all")
	_check(_run(console, "currency gold lots").contains("usage"), "currency rejects a non-number")
	var saves: String = DIR + "/saves"
	DirAccess.make_dir_recursive_absolute(saves)
	_write(saves + "/slot_1.json", "{}")
	_write(saves + "/slot_1.json.bak", "{}")
	var removed: int = console.call("delete_saves", saves)
	_check(removed == 2 and DirAccess.get_files_at(saves).is_empty(), "delete_saves")
	_check(_run(console, "reset_progress").contains("reset_progress yes"), "reset_progress asks to confirm")
	var reset: Array[bool] = [false]
	console.set("reset_progress_hook", func() -> void: reset[0] = true)
	_check(_run(console, "reset_progress yes").contains("reset") and reset[0], "reset_progress calls the game hook")


func _check_errors(console: Node, error_log: Node) -> void:
	push_warning("dev_console_check warning on purpose")
	var recent: PackedStringArray = error_log.call("recent", 5)
	_check(recent.size() > 0 and recent[recent.size() - 1].contains("on purpose"), "ErrorLog captures warnings")
	_check(_run(console, "errors 3").contains("on purpose"), "errors prints the log")
	var log_dir: String = DIR + "/logs"
	error_log.call("start_session", log_dir, DIR + "/crashes")
	var marker: String = "%s/running_%d.json" % [log_dir, OS.get_process_id()]
	_check(FileAccess.file_exists(marker), "session writes running_<pid>.json")
	push_warning("dev_console_check after start")
	error_log.call("end_session")
	_check(not FileAccess.file_exists(marker), "clean exit removes running_<pid>.json")
	var files: PackedStringArray = DirAccess.get_files_at(log_dir)
	var text: String = FileAccess.get_file_as_string(log_dir + "/" + files[0]) if files.size() == 1 else ""
	_check(text.contains("after start") and text.contains("clean exit"), "error file has the session's warnings")
	var report: String = str(error_log.call("write_report", "extra stats", DIR + "/reports"))
	_check(FileAccess.get_file_as_string(report).contains("extra stats"), "write_report bundles a file")


func _check_crash(error_log: Node) -> void:
	var log_dir: String = DIR + "/crash_logs"
	var crash_dir: String = DIR + "/crashes"
	DirAccess.make_dir_recursive_absolute(log_dir)
	_write(log_dir + "/errors_old.log", "[1.0s] error: boom in the old session")
	_write(log_dir + "/godot2026-01-01T00.00.00.log", "line\nhandle_crash: Program crashed with signal 11\n")
	var marker: Dictionary = {"pid": 0, "started": "then", "errors_file": log_dir + "/errors_old.log", "from_editor": true}
	_write(log_dir + "/running_0.json", JSON.stringify(marker))
	var path: String = str(error_log.call("collect_crash", log_dir, crash_dir))
	var text: String = FileAccess.get_file_as_string(path) if path != "" else ""
	_check(text.contains("boom in the old session") and text.contains("signal 11"), "a crash becomes a report")
	_check(not FileAccess.file_exists(log_dir + "/running_0.json"), "the crash is reported once")
	DirAccess.remove_absolute(log_dir + "/godot2026-01-01T00.00.00.log")
	_write(log_dir + "/running_0.json", JSON.stringify(marker))
	_check(str(error_log.call("collect_crash", log_dir, crash_dir)) == "", "editor Stop is not a crash")
	marker["from_editor"] = false
	_write(log_dir + "/running_0.json", JSON.stringify(marker))
	_check(str(error_log.call("collect_crash", log_dir, crash_dir)) != "", "an exported game that just stops is")
	if OS.get_name() == "macOS" or OS.get_name() == "Linux":
		var other: int = OS.create_process("sleep", PackedStringArray(["30"]))
		marker["pid"] = other
		_write(log_dir + "/running_%d.json" % other, JSON.stringify(marker))
		_check(str(error_log.call("collect_crash", log_dir, crash_dir)) == "", "a copy still running is not a crash")
		OS.kill(other)


func _run(console: Node, line: String) -> String:
	return str(console.call("run", line))


func _check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		_fails += 1


func _write(path: String, text: String) -> void:
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _clean(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for sub: String in DirAccess.get_directories_at(dir):
		_clean(dir + "/" + sub)
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + "/" + f)
	DirAccess.remove_absolute(dir)


func _finish() -> void:
	print("RESULT ", "OK" if _fails == 0 else "FAILED")
	quit(1 if _fails > 0 else 0)

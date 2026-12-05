extends Node
## Autoload "ErrorLog" (keep it first in [autoload]). Records every engine and script error and
## warning in every build, so problems a tester hits reach you.
## - user://logs/errors_<time>.log   this session's errors and warnings, with script backtraces.
## - user://crashes/crash_<time>.txt a session that never exited cleanly leaves logs/running_<pid>.json;
##   the next launch turns it into a crash report: that session's errors plus the tail of Godot's
##   own log, where a native crash prints its backtrace. Stopping a run from the editor is not a crash.
## - user://reports/report_<time>.txt  write_report() (console: `report`) bundles it all to send.
## Read them on the Mac with `gdp logs`. Headless runs (`gdp verify`) keep errors in memory only.

const LOG_DIR: String = "user://logs"
const CRASH_DIR: String = "user://crashes"
const REPORT_DIR: String = "user://reports"
const KEEP_FILES: int = 10
const KEEP_IN_MEMORY: int = 300
const GODOT_LOG_TAIL: int = 150
const KINDS: PackedStringArray = ["error", "warning", "script", "shader"]

## Crash report written at this launch, or "".
var crash_report: String = ""

var _capture: Capture
var _log_dir: String = ""
var _marker: String = ""


## Engine loggers run on any thread, so everything here is behind one mutex.
## Never print from inside: the output would come straight back to this logger.
class Capture:
	extends Logger
	var entries: PackedStringArray = []
	var messages: PackedStringArray = []
	var errors: int = 0
	var warnings: int = 0
	var file: FileAccess
	var lock: Mutex = Mutex.new()

	func _log_error(function: String, file_name: String, line: int, code: String, rationale: String,
			_editor_notify: bool, error_type: int, script_backtraces: Array[ScriptBacktrace]) -> void:
		var kind: String = KINDS[error_type] if error_type >= 0 and error_type < KINDS.size() else "error"
		var text: String = "[%.3fs] %s: %s\n    at %s (%s:%d)" % [
			Time.get_ticks_msec() / 1000.0, kind, rationale if rationale != "" else code, function, file_name, line]
		for trace: ScriptBacktrace in script_backtraces:
			if trace != null and not trace.is_empty():
				text += "\n" + trace.format(4, 4).rstrip("\n")
		lock.lock()
		if error_type == ERROR_TYPE_WARNING:
			warnings += 1
		else:
			errors += 1
		entries.append(text)
		if entries.size() > KEEP_IN_MEMORY:
			entries.remove_at(0)
		if file != null:
			file.store_line(text)
			file.flush()
		lock.unlock()

	func _log_message(message: String, _error: bool) -> void:
		lock.lock()
		messages.append(message.rstrip("\n"))
		if messages.size() > KEEP_IN_MEMORY:
			messages.remove_at(0)
		lock.unlock()


func _init() -> void:
	_capture = Capture.new()
	OS.add_logger(_capture)


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	start_session()


## Opens this session's error file and turns leftover running_<pid>.json files into crash reports.
func start_session(log_dir: String = LOG_DIR, crash_dir: String = CRASH_DIR) -> void:
	end_session()
	_log_dir = log_dir
	DirAccess.make_dir_recursive_absolute(log_dir)
	crash_report = collect_crash(log_dir, crash_dir)
	var stamp: String = _stamp()
	var path: String = "%s/errors_%s_%d.log" % [log_dir, stamp, OS.get_process_id()]
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.store_line("# %s %s, %s, started %s" % [_game_name(), _version(), _engine(), stamp])
	_capture.lock.lock()
	for entry: String in _capture.entries:
		file.store_line(entry)
	_capture.file = file
	_capture.lock.unlock()
	_marker = "%s/running_%d.json" % [log_dir, OS.get_process_id()]
	var marker: FileAccess = FileAccess.open(_marker, FileAccess.WRITE)
	if marker != null:
		marker.store_string(JSON.stringify({
			"pid": OS.get_process_id(), "started": stamp, "errors_file": path,
			"from_editor": OS.has_feature("editor_runtime"), "version": _version(),
		}))
		marker.close()
	_prune(log_dir, "errors_", KEEP_FILES)
	_prune(crash_dir, "crash_", KEEP_FILES)


## Clean exit: closes the error file and removes this session's running_<pid>.json.
func end_session() -> void:
	_capture.lock.lock()
	if _capture.file != null:
		_capture.file.store_line("# clean exit")
		_capture.file.close()
		_capture.file = null
	_capture.lock.unlock()
	if _marker != "" and FileAccess.file_exists(_marker):
		DirAccess.remove_absolute(_marker)
	_marker = ""


## Turns every running_<pid>.json left by a session that is gone into a crash report.
## Returns the newest report path, or "" when every earlier session ended cleanly.
func collect_crash(log_dir: String = LOG_DIR, crash_dir: String = CRASH_DIR) -> String:
	var newest: String = ""
	if not DirAccess.dir_exists_absolute(log_dir):
		return ""
	for f: String in DirAccess.get_files_at(log_dir):
		if f.begins_with("running_") and f.ends_with(".json"):
			var report: String = _crash_from(log_dir + "/" + f, log_dir, crash_dir)
			if report != "":
				newest = report
	return newest


func _crash_from(marker_path: String, log_dir: String, crash_dir: String) -> String:
	var json: JSON = JSON.new()
	var info: Dictionary = {}
	if json.parse(FileAccess.get_file_as_string(marker_path)) == OK and typeof(json.data) == TYPE_DICTIONARY:
		info = json.data
	var pid: int = _int_of(info.get("pid", 0))
	if pid == OS.get_process_id() or _alive(pid):
		return ""  # this session, or another copy of the game still running
	DirAccess.remove_absolute(marker_path)
	var engine_log: String = _tail(_previous_godot_log(log_dir), GODOT_LOG_TAIL)
	var native_crash: bool = engine_log.contains("Program crashed")
	if info.get("from_editor", false) == true and not native_crash:
		return ""  # the editor's Stop button kills the game; that is not a crash
	var errors_file: String = str(info.get("errors_file", ""))
	var lines: PackedStringArray = [
		"CRASH REPORT  %s %s" % [_game_name(), str(info.get("version", ""))],
		"session started %s, found %s" % [str(info.get("started", "?")), _stamp()],
		"cause: %s" % ("native crash (backtrace in the engine log below)" if native_crash
			else "the game stopped without a clean exit (crash, freeze then force quit, or killed)"),
		_machine(),
		"",
		"== errors that session ==",
		FileAccess.get_file_as_string(errors_file) if FileAccess.file_exists(errors_file) else "(no error file)",
		"== engine log, last %d lines ==" % GODOT_LOG_TAIL,
		engine_log if engine_log != "" else "(file logging off, nothing kept)",
	]
	DirAccess.make_dir_recursive_absolute(crash_dir)
	var path: String = "%s/crash_%s_%d.txt" % [crash_dir, _stamp(), pid]
	var out: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return ""
	out.store_string("\n".join(lines) + "\n")
	out.close()
	return path


## OS.is_process_running() only knows child processes, so ask the system (macOS, Linux).
func _alive(pid: int) -> bool:
	if pid <= 0 or not (OS.get_name() == "macOS" or OS.get_name() == "Linux"):
		return false
	return OS.execute("kill", PackedStringArray(["-0", str(pid)])) == 0


## Last `count` errors and warnings, oldest first.
func recent(count: int = 20) -> PackedStringArray:
	_capture.lock.lock()
	var all: PackedStringArray = _capture.entries.duplicate()
	_capture.lock.unlock()
	return all.slice(maxi(0, all.size() - count))


func counts() -> Dictionary:
	_capture.lock.lock()
	var out: Dictionary = {"errors": _capture.errors, "warnings": _capture.warnings}
	_capture.lock.unlock()
	return out


func crash_reports(crash_dir: String = CRASH_DIR) -> PackedStringArray:
	var out: PackedStringArray = []
	if DirAccess.dir_exists_absolute(crash_dir):
		for f: String in DirAccess.get_files_at(crash_dir):
			if f.begins_with("crash_"):
				out.append(crash_dir + "/" + f)
	out.sort()
	return out


## One file with everything needed to look into a problem. `extra` is added as-is (perf stats).
func write_report(extra: String = "", report_dir: String = REPORT_DIR) -> String:
	_capture.lock.lock()
	var entries: PackedStringArray = _capture.entries.duplicate()
	var messages: PackedStringArray = _capture.messages.duplicate()
	var errors: int = _capture.errors
	var warnings: int = _capture.warnings
	_capture.lock.unlock()
	var lines: PackedStringArray = [
		"REPORT  %s %s, %s" % [_game_name(), _version(), _stamp()],
		_machine(),
		"scene: %s" % _scene(),
		extra,
		"",
		"== this session: %d errors, %d warnings ==" % [errors, warnings],
		"\n".join(entries) if not entries.is_empty() else "(none)",
		"",
		"== last %d output lines ==" % mini(messages.size(), 80),
		"\n".join(messages.slice(maxi(0, messages.size() - 80))),
	]
	var crashes: PackedStringArray = crash_reports()
	for path: String in crashes.slice(maxi(0, crashes.size() - 3)):
		lines.append("")
		lines.append("== %s ==" % path.get_file())
		lines.append(FileAccess.get_file_as_string(path))
	DirAccess.make_dir_recursive_absolute(report_dir)
	var path: String = "%s/report_%s.txt" % [report_dir, _stamp()]
	var out: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		return ""
	out.store_string("\n".join(lines) + "\n")
	out.close()
	return path


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_EXIT_TREE:
		end_session()
	elif what == NOTIFICATION_PREDELETE:
		OS.remove_logger(_capture)


func _previous_godot_log(log_dir: String) -> String:
	var setting: String = str(ProjectSettings.get_setting("debug/file_logging/log_path", "user://logs/godot.log"))
	var dir: String = setting.get_base_dir() if log_dir == LOG_DIR else log_dir
	var base: String = setting.get_file().get_basename()
	var best: String = ""
	var best_time: int = -1
	if not DirAccess.dir_exists_absolute(dir):
		return ""
	for f: String in DirAccess.get_files_at(dir):
		if f.begins_with(base) and f.ends_with(".log") and f != setting.get_file():
			var t: int = FileAccess.get_modified_time(dir + "/" + f)
			if t > best_time:
				best_time = t
				best = dir + "/" + f
	return best


func _tail(path: String, count: int) -> String:
	if path == "" or not FileAccess.file_exists(path):
		return ""
	var lines: PackedStringArray = FileAccess.get_file_as_string(path).split("\n")
	return "\n".join(lines.slice(maxi(0, lines.size() - count)))


func _prune(dir: String, prefix: String, keep: int) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	var files: PackedStringArray = []
	for f: String in DirAccess.get_files_at(dir):
		if f.begins_with(prefix):
			files.append(f)
	files.sort()
	for i: int in maxi(0, files.size() - keep):
		DirAccess.remove_absolute(dir + "/" + files[i])


func _machine() -> String:
	var mem: Dictionary = OS.get_memory_info()
	var ram: float = _int_of(mem.get("physical", 0)) / 1073741824.0
	return "%s, %s %s, CPU %s (%d threads), GPU %s, %.0f GB RAM" % [
		_engine(), OS.get_name(), OS.get_version(), OS.get_processor_name(), OS.get_processor_count(),
		RenderingServer.get_video_adapter_name(), ram]


func _int_of(raw: Variant) -> int:
	if typeof(raw) != TYPE_FLOAT and typeof(raw) != TYPE_INT:
		return 0
	var as_float: float = raw  # JSON numbers are floats; typed local first, then int()
	return int(as_float)


func _scene() -> String:
	if not is_inside_tree():
		return "?"
	var current: Node = get_tree().current_scene
	return current.scene_file_path if current != null else "(none)"


func _game_name() -> String:
	return str(ProjectSettings.get_setting("application/config/name", "game"))


func _version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", ""))


func _engine() -> String:
	return "Godot " + str(Engine.get_version_info()["string"])


func _stamp() -> String:
	return Time.get_datetime_string_from_system().replace(":", "-")

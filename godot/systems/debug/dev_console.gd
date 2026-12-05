extends CanvasLayer
## Autoload "DevConsole". F1 opens it in debug builds (editor runs, debug exports) and in exports
## with the custom feature "dev_console". In a release export it never opens and every cheat stays off.
## `help` lists commands. Up/Down: history, Tab: complete, Esc: close. The game pauses while it is open.
## Launch with commands: godot --path . -- --console="god on; unlock all"
##
## Wire your game in (each hook is optional; a command without its hook says what is missing):
## In game scripts reach it as get_node_or_null("/root/DevConsole"): the bare name breaks headless checks
## that load your scripts before autoloads exist. Below, DevConsole means that node.
##   DevConsole.reset_progress_hook = func() -> void: ...           # default: delete user://saves
##   DevConsole.unlockables_hook = func() -> PackedStringArray: return ["level_2", "boots"]
##   DevConsole.unlock_hook = func(id: String) -> bool: ...          # false = unknown id
##   DevConsole.currencies_hook = func() -> PackedStringArray: return ["gold", "gems"]
##   DevConsole.set_currency_hook = func(currency: String, amount: int) -> bool: ...
##   if DevConsole.god_mode: return                                  # first line of take_damage()
## Your own command (returns what to print):
##   DevConsole.register("spawn", func(args: PackedStringArray) -> String: ..., "spawn <enemy>: one at the player")

signal god_mode_changed(on: bool)

const TOGGLE_KEY: Key = KEY_F1
const MAX_LINES: int = 400
const SAVE_DIR: String = "user://saves"

var enabled: bool = OS.is_debug_build() or OS.has_feature("dev_console")
## Read this in damage code. Always false when the console is disabled.
var god_mode: bool = false:
	set(value):
		god_mode = value and enabled
var reset_progress_hook: Callable
var unlockables_hook: Callable
var unlock_hook: Callable
var currencies_hook: Callable
var set_currency_hook: Callable

var _commands: Dictionary[String, Callable] = {}
var _help: Dictionary[String, String] = {}
var _history: PackedStringArray = []
var _history_at: int = 0
var _was_paused: bool = false
var _panel: PanelContainer
var _output: RichTextLabel
var _entry: LineEdit
var _fps_label: Label


func _ready() -> void:
	layer = 127
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_register_builtins()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--console="):
			_run_startup.call_deferred(arg.trim_prefix("--console="))


## Adds a command. `fn` takes PackedStringArray (the words after the name) and returns a String.
func register(command: String, fn: Callable, help_line: String = "") -> void:
	_commands[command] = fn
	_help[command] = help_line if help_line != "" else command


func unregister(command: String) -> void:
	_commands.erase(command)
	_help.erase(command)


## Runs one line ("a; b" runs both) and returns the output. Also how tests drive the console.
func run(line: String) -> String:
	var outputs: PackedStringArray = []
	for part: String in line.split(";", false):
		var words: PackedStringArray = part.strip_edges().split(" ", false)
		if words.is_empty():
			continue
		var command: String = words[0].to_lower()
		var out: String
		if not enabled:
			out = "dev console is disabled in this build"
		elif not _commands.has(command):
			out = "unknown command '%s' (help lists them)" % command
		else:
			var raw: Variant = _commands[command].call(words.slice(1))
			out = str(raw) if raw != null else ""
		outputs.append(out)
		_print("> " + part.strip_edges())
		if out != "":
			_print(out)
	return "\n".join(outputs)


func is_open() -> bool:
	return _panel.visible


func toggle() -> void:
	if not enabled:
		return
	_panel.visible = not _panel.visible
	if _panel.visible:
		_was_paused = get_tree().paused
		get_tree().paused = true
		_entry.grab_focus.call_deferred()
	else:
		_entry.release_focus()
		get_tree().paused = _was_paused


## Deletes every file in the save folder (and its backups). Returns how many.
func delete_saves(dir: String = SAVE_DIR) -> int:
	var removed: int = 0
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			if DirAccess.remove_absolute(dir + "/" + f) == OK:
				removed += 1
	return removed


## Memory, CPU, GPU and scene numbers as text (console `stats`, crash reports).
func stats_text() -> String:
	var rid: RID = get_viewport().get_viewport_rid()
	var mb: float = 1048576.0
	var mem: Dictionary = OS.get_memory_info()
	var free_raw: Variant = mem.get("available", 0)
	var free_bytes: int = free_raw if typeof(free_raw) == TYPE_INT else 0
	var free_mb: float = free_bytes / mb
	return "\n".join(PackedStringArray([
		"FPS %d (cap %s, vsync %s)" % [Engine.get_frames_per_second(),
			str(Engine.max_fps) if Engine.max_fps > 0 else "none", _vsync_name()],
		"CPU  process %.2f ms, physics %.2f ms, render %.2f ms" % [
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			RenderingServer.viewport_get_measured_render_time_cpu(rid)],
		"GPU  frame %.2f ms, %s" % [RenderingServer.viewport_get_measured_render_time_gpu(rid),
			RenderingServer.get_video_adapter_name()],
		"RAM  game %s, machine free %.0f MB" % [ram_text(), free_mb],
		"VRAM %.1f MB (textures %.1f, buffers %.1f)" % [
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / mb,
			Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / mb,
			Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / mb],
		"objects %d, nodes %d, orphan nodes %d, resources %d" % [
			int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))],
		"draw calls %d, primitives %d" % [
			int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
			int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))],
	]))


## Godot counts its own memory only in debug builds; a release build reports 0.
static func ram_text() -> String:
	if OS.get_static_memory_usage() == 0:
		return "not tracked in release builds (Activity Monitor shows it)"
	return "%.1f MB (peak %.1f)" % [OS.get_static_memory_usage() / 1048576.0, OS.get_static_memory_peak_usage() / 1048576.0]


func _register_builtins() -> void:
	register("help", _cmd_help, "help [command]: list commands")
	register("clear", _cmd_clear, "clear: empty the console")
	register("reset_progress", _cmd_reset_progress, "reset_progress yes: delete all progress and reload the scene")
	register("unlock", _cmd_unlock, "unlock | unlock all | unlock <id> [<id> ...]")
	register("currency", _cmd_currency, "currency | currency <name> <amount> | currency all <amount>")
	register("god", _cmd_god, "god [on|off]: take no damage")
	register("fps", _cmd_fps, "fps: show or hide the frame rate counter")
	register("fps_cap", _cmd_fps_cap, "fps_cap <n>: limit the frame rate (0 = no limit)")
	register("vsync", _cmd_vsync, "vsync on|off")
	register("stats", _cmd_stats, "stats: memory, CPU, GPU and scene numbers now")
	register("overlay", _cmd_overlay, "overlay: live stats in the corner (also the ` key)")
	register("gc", _cmd_gc, "gc: memory now, and orphan nodes (Godot's usual leak)")
	register("errors", _cmd_errors, "errors [n]: last n errors and warnings this session (default 10)")
	register("crashes", _cmd_crashes, "crashes [n]: list crash reports, or print number n")
	register("report", _cmd_report, "report: write one file with errors, crashes and stats to send")
	register("crash_test", _cmd_crash_test, "crash_test yes: crash on purpose to test crash reports")


func _cmd_help(args: PackedStringArray) -> String:
	if not args.is_empty():
		return _help[args[0]] if _help.has(args[0]) else "unknown command '%s'" % args[0]
	var names: Array[String] = []
	names.assign(_commands.keys())
	names.sort()
	var lines: PackedStringArray = []
	for command: String in names:
		lines.append("  " + _help[command])
	return "\n".join(lines)


func _cmd_clear(_args: PackedStringArray) -> String:
	_output.clear()
	return ""


func _cmd_reset_progress(args: PackedStringArray) -> String:
	if args.is_empty() or args[0] != "yes":
		return "this deletes all progress. Type: reset_progress yes"
	var out: String
	if reset_progress_hook.is_valid():
		reset_progress_hook.call()
		out = "progress reset by the game"
	else:
		out = "deleted %d save files in %s (set DevConsole.reset_progress_hook to clear more)" % [delete_saves(), SAVE_DIR]
	if is_inside_tree() and get_tree().current_scene != null:
		get_tree().reload_current_scene.call_deferred()
		out += ", reloading the scene"
	return out


func _cmd_unlock(args: PackedStringArray) -> String:
	var known: PackedStringArray = _strings(unlockables_hook)
	if args.is_empty():
		return "unlockable: " + (", ".join(known) if not known.is_empty() else "(set DevConsole.unlockables_hook)")
	if not unlock_hook.is_valid():
		return "this game has no unlocks wired yet: set DevConsole.unlock_hook"
	var ids: PackedStringArray = known if args[0] == "all" else args
	if ids.is_empty():
		return "nothing to unlock: set DevConsole.unlockables_hook"
	var done: PackedStringArray = []
	var failed: PackedStringArray = []
	for id: String in ids:
		if unlock_hook.call(id) == true:
			done.append(id)
		else:
			failed.append(id)
	return "unlocked %d: %s%s" % [done.size(), ", ".join(done),
		"" if failed.is_empty() else "\nunknown: " + ", ".join(failed)]


func _cmd_currency(args: PackedStringArray) -> String:
	var names: PackedStringArray = _strings(currencies_hook)
	if args.is_empty():
		return "currencies: " + (", ".join(names) if not names.is_empty() else "(set DevConsole.currencies_hook)")
	if args.size() < 2 or not args[1].is_valid_int():
		return "usage: currency <name> <amount>  or  currency all <amount>"
	if not set_currency_hook.is_valid():
		return "this game has no currencies wired yet: set DevConsole.set_currency_hook"
	var amount: int = args[1].to_int()
	var targets: PackedStringArray = names if args[0] == "all" else PackedStringArray([args[0]])
	var lines: PackedStringArray = []
	for currency: String in targets:
		lines.append("%s = %d" % [currency, amount] if set_currency_hook.call(currency, amount) == true
			else "unknown currency '%s'" % currency)
	return "\n".join(lines) if not lines.is_empty() else "no currencies: set DevConsole.currencies_hook"


func _cmd_god(args: PackedStringArray) -> String:
	var on: bool = not god_mode
	if not args.is_empty():
		on = args[0] == "on" or args[0] == "1" or args[0] == "true"
	god_mode = on
	god_mode_changed.emit(god_mode)
	return "god mode " + ("ON" if god_mode else "off")


func _cmd_fps(_args: PackedStringArray) -> String:
	_fps_label.visible = not _fps_label.visible
	return "fps counter " + ("on" if _fps_label.visible else "off")


func _cmd_fps_cap(args: PackedStringArray) -> String:
	if args.is_empty() or not args[0].is_valid_int() or args[0].to_int() < 0:
		return "usage: fps_cap <n>  (0 = no limit; now %d)" % Engine.max_fps
	Engine.max_fps = args[0].to_int()
	return "frame rate cap " + (str(Engine.max_fps) if Engine.max_fps > 0 else "off")


func _cmd_vsync(args: PackedStringArray) -> String:
	if args.is_empty():
		return "vsync is " + _vsync_name()
	var on: bool = args[0] == "on" or args[0] == "1"
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if on else DisplayServer.VSYNC_DISABLED)
	return "vsync " + _vsync_name()


func _cmd_stats(_args: PackedStringArray) -> String:
	return stats_text()


func _cmd_overlay(_args: PackedStringArray) -> String:
	var overlay: CanvasLayer = get_node_or_null("/root/DebugOverlay") as CanvasLayer
	if overlay == null:
		return "no DebugOverlay autoload in this game"
	overlay.visible = not overlay.visible
	return "overlay " + ("on" if overlay.visible else "off")


func _cmd_gc(_args: PackedStringArray) -> String:
	# GDScript frees objects by reference count the moment the last one goes, so there is no
	# collector to run. Memory that grows comes from nodes removed from the tree but never freed.
	var lines: PackedStringArray = [
		"Godot has no garbage collector to run: objects free when their last reference goes.",
		"RAM %s, objects %d, resources %d" % [ram_text(),
			int(Performance.get_monitor(Performance.OBJECT_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT))],
	]
	if not OS.is_debug_build():
		lines.append("orphan node list needs a debug build")
		return "\n".join(lines)
	var ids: Array[int] = Node.get_orphan_node_ids()
	lines.append("orphan nodes %d%s" % [ids.size(), " (removed but never freed: call queue_free())" if not ids.is_empty() else ""])
	for i: int in mini(ids.size(), 20):
		var node: Node = instance_from_id(ids[i]) as Node
		if node != null:
			lines.append("  %s (%s) %s" % [node.name, node.get_class(), node.scene_file_path])
	return "\n".join(lines)


func _cmd_errors(args: PackedStringArray) -> String:
	var error_log: Node = get_node_or_null("/root/ErrorLog")
	if error_log == null:
		return "no ErrorLog autoload in this game"
	var count: int = args[0].to_int() if not args.is_empty() and args[0].is_valid_int() else 10
	var raw: Variant = error_log.call("recent", count)
	var entries: PackedStringArray = raw if typeof(raw) == TYPE_PACKED_STRING_ARRAY else PackedStringArray()
	var totals: Variant = error_log.call("counts")
	var header: String = "this session: %s" % str(totals)
	return header + ("\n" + "\n".join(entries) if not entries.is_empty() else "\nno errors or warnings")


func _cmd_crashes(args: PackedStringArray) -> String:
	var error_log: Node = get_node_or_null("/root/ErrorLog")
	if error_log == null:
		return "no ErrorLog autoload in this game"
	var raw: Variant = error_log.call("crash_reports")
	var paths: PackedStringArray = raw if typeof(raw) == TYPE_PACKED_STRING_ARRAY else PackedStringArray()
	if paths.is_empty():
		return "no crash reports"
	if not args.is_empty() and args[0].is_valid_int():
		var n: int = args[0].to_int()
		if n < 1 or n > paths.size():
			return "pick 1 to %d" % paths.size()
		return FileAccess.get_file_as_string(paths[n - 1])
	var lines: PackedStringArray = []
	for i: int in paths.size():
		lines.append("  %d  %s" % [i + 1, paths[i].get_file()])
	return "crash reports (crashes <n> prints one):\n" + "\n".join(lines)


func _cmd_report(_args: PackedStringArray) -> String:
	var error_log: Node = get_node_or_null("/root/ErrorLog")
	if error_log == null:
		return "no ErrorLog autoload in this game"
	var path: String = str(error_log.call("write_report", stats_text()))
	if path == "":
		return "could not write the report"
	if DisplayServer.get_name() != "headless":
		OS.shell_show_in_file_manager(ProjectSettings.globalize_path(path))
	return "wrote " + ProjectSettings.globalize_path(path)


func _cmd_crash_test(args: PackedStringArray) -> String:
	if args.is_empty() or args[0] != "yes":
		return "this crashes the game on purpose. Type: crash_test yes"
	OS.crash("crash_test from the dev console")
	return ""


func _strings(fn: Callable) -> PackedStringArray:
	if not fn.is_valid():
		return PackedStringArray()
	var raw: Variant = fn.call()
	if typeof(raw) == TYPE_PACKED_STRING_ARRAY:
		return raw
	var out: PackedStringArray = []
	if typeof(raw) == TYPE_ARRAY:
		var items: Array = raw
		for item: Variant in items:
			out.append(str(item))
	return out


func _vsync_name() -> String:
	return "off" if DisplayServer.window_get_vsync_mode() == DisplayServer.VSYNC_DISABLED else "on"


func _run_startup(commands: String) -> void:
	for i: int in 2:  # let a frame render so stats have numbers
		await get_tree().process_frame
	print(run(commands))


func _print(text: String) -> void:
	_output.add_text(text + "\n")
	while _output.get_paragraph_count() > MAX_LINES:
		_output.remove_paragraph(0)


func _build_ui() -> void:
	_fps_label = Label.new()
	_fps_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_fps_label.offset_left = -120.0
	_fps_label.offset_right = -12.0
	_fps_label.offset_top = 8.0
	_fps_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fps_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_fps_label.add_theme_constant_override("outline_size", 6)
	_fps_label.visible = false
	add_child(_fps_label)

	_panel = PanelContainer.new()
	_panel.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_panel.anchor_bottom = 0.45
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.08, 0.92)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 8.0
	style.content_margin_bottom = 8.0
	_panel.add_theme_stylebox_override("panel", style)
	_panel.visible = false
	add_child(_panel)
	var box: VBoxContainer = VBoxContainer.new()
	_panel.add_child(box)
	_output = RichTextLabel.new()
	_output.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_output.scroll_following = true
	_output.selection_enabled = true
	var mono: SystemFont = SystemFont.new()
	mono.font_names = PackedStringArray(["Menlo", "Consolas", "DejaVu Sans Mono", "monospace"])
	_output.add_theme_font_override("normal_font", mono)
	box.add_child(_output)
	_entry = LineEdit.new()
	_entry.placeholder_text = "command (help, Tab completes, Esc closes)"
	_entry.keep_editing_on_text_submit = true
	_entry.text_submitted.connect(_on_submit)
	_entry.gui_input.connect(_on_input_key)
	box.add_child(_entry)
	_print("dev console: type help. %s" % ("" if enabled else "(disabled in this build)"))


func _on_submit(text: String) -> void:
	_entry.clear()
	if text.strip_edges() == "":
		return
	_history.append(text)
	_history_at = _history.size()
	run(text)


func _on_input_key(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed:
		return
	match key.keycode:
		KEY_UP, KEY_DOWN:
			if _history.is_empty():
				return
			_history_at = clampi(_history_at + (-1 if key.keycode == KEY_UP else 1), 0, _history.size())
			_entry.text = _history[_history_at] if _history_at < _history.size() else ""
			_entry.caret_column = _entry.text.length()
		KEY_TAB:
			var matches: PackedStringArray = []
			for command: String in _commands:
				if command.begins_with(_entry.text.strip_edges()):
					matches.append(command)
			if matches.size() == 1:
				_entry.text = matches[0] + " "
				_entry.caret_column = _entry.text.length()
			elif matches.size() > 1:
				_print("  ".join(matches))
		KEY_ESCAPE:
			toggle()
		_:
			return
	_entry.accept_event()


func _input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.keycode == TOGGLE_KEY:
		toggle()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _fps_label.visible:
		_fps_label.text = "%d FPS\n%.1f ms" % [Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second())]

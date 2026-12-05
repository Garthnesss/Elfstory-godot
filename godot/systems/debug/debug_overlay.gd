extends CanvasLayer
## Autoload "DebugOverlay". Press ` / ~ to toggle. Works in exported tester builds.
## Add a project line:  DebugOverlay.watch("speed", func() -> String: return "%.1f" % speed)

var _label: Label
var _watches: Dictionary[String, Callable] = {}


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_label = Label.new()
	_label.position = Vector2(12, 12)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	add_child(_label)
	visible = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)


func watch(label: String, value: Callable) -> void:
	_watches[label] = value


func unwatch(label: String) -> void:
	_watches.erase(label)


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key != null and key.pressed and not key.echo and key.physical_keycode == KEY_QUOTELEFT:
		visible = not visible


func _process(_delta: float) -> void:
	if not visible:
		return
	var lines: PackedStringArray = [
		"FPS %d" % Engine.get_frames_per_second(),
		"process %.2f ms" % (Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0),
		"physics %.2f ms" % (Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0),
		"GPU %.2f ms" % RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()),
		"RAM %s" % ("%.0f MB" % (OS.get_static_memory_usage() / 1048576.0) if OS.get_static_memory_usage() > 0 else "n/a (release)"),
		"draw calls %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives %d" % int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"VRAM %.0f MB" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"orphans %d" % int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)),
	]
	for label: String in _watches:
		var fn: Callable = _watches[label]
		if fn.is_valid():
			lines.append("%s %s" % [label, str(fn.call())])
	_label.text = "\n".join(lines)

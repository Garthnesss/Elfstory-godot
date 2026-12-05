class_name DevCheats
extends RefCounted
## Connects ElfStory to the dev console (F1, `help`). Main.gd calls DevCheats.wire(self) in _ready,
## so a reloaded scene wires itself again.
## - god: the Rust core skips damage to the player (enemies, damage over time, spore bursts),
##   kept across new and loaded games.
## - unlock: highspire, cinderwatch, town (Blacksmith at Pondside, Tier 3), story (Malakor defeated).
## - currency: gold, skill_points, attribute_points.
## - reset_progress yes: moves the save folder to user://reset_backup_<time>/ (nothing is deleted);
##   the console then reloads the scene.
## Bridge calls go through call("debug_..."): those functions exist only in debug builds, and a
## direct call breaks the whole script in a release export (AGENTS.md, Release Gate).


static func wire(main: Node) -> void:
	var console: Node = main.get_node_or_null("/root/DevConsole")
	var session: Object = main.get("session")
	if console == null or session == null or not session.has_method("debug_set_god"):
		return # release export or no bridge: the console stays without cheats
	session.call("debug_set_god", UiKit.as_flag(console.get("god_mode")))
	# Bound to the session, so the connection goes away with it when the scene reloads.
	var on_god := Callable(session, "debug_set_god")
	if not console.is_connected("god_mode_changed", on_god):
		console.connect("god_mode_changed", on_god)
	console.set("unlockables_hook", func() -> PackedStringArray:
		return str(session.call("debug_unlockables")).split(",", false))
	console.set("unlock_hook", func(id: String) -> bool:
		return _changed(main, UiKit.as_flag(session.call("debug_unlock", id))))
	console.set("currencies_hook", func() -> PackedStringArray:
		return str(session.call("debug_currencies")).split(",", false))
	console.set("set_currency_hook", func(currency: String, amount: int) -> bool:
		return _changed(main, UiKit.as_flag(session.call("debug_set_currency", currency, amount))))
	console.set("reset_progress_hook", func() -> void: move_saves(str(main.call("save_dir"))))


## Moves every save slot aside. Returns the backup folder, or "" when there was nothing to move.
static func move_saves(save_dir: String, backup_root: String = "user://") -> String:
	if not DirAccess.dir_exists_absolute(save_dir):
		return ""
	var stamp := Time.get_datetime_string_from_system().replace(":", "-")
	var backup := ProjectSettings.globalize_path(backup_root).path_join("reset_backup_" + stamp)
	DirAccess.make_dir_recursive_absolute(backup)
	if DirAccess.rename_absolute(save_dir, backup.path_join("saves")) != OK:
		push_warning("DevCheats: could not move %s" % save_dir)
		return ""
	print("DevCheats: saves moved to %s" % backup)
	return backup


static func _changed(main: Node, ok: bool) -> bool:
	if ok:
		main.call("refresh")
		main.call("autosave") # skipped on the title screen and in capture runs
	return ok

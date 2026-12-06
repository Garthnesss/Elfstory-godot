extends Node3D
## ElfStory Reborn — Milestone 2 Godot front-end (vertical slice).
##
## Every rule lives in the Rust core (`elfstory-core`) behind the
## ElfStorySession GDExtension bridge. This script is a pure view:
## it renders the `state_json()` snapshot (tile grid + entities + HUD data)
## and forwards player intent (move / interact / town / merchant calls).
##
## Coordinate mapping: snapshot tile (x, y) -> world (x, 0, y), tile centres
## on integer coordinates, ground tops at y = 0. Placement x/z from
## `placements_json()` are already tile coords, so they drop straight in.

const WATER_SHADER: Shader = preload("res://water.gdshader")
const TILE_SHADER: Shader = preload("res://tile.gdshader")
const Grass := preload("res://grass.gd")
const OakhavenDiorama := preload("res://oakhaven_diorama.gd")
const Look := preload("res://look.gd")
const DungeonLook := preload("res://dungeon_look.gd")
const DungeonShape := preload("res://dungeon_shape.gd")
## Zones whose "floor" tiles grow meadow grass + wildflowers (grass.gd).
const GRASS_ZONES := ["oakhaven", "overworld"]
const MOVE_REPEAT := 0.16 # held-key step interval, seconds

# Tile kinds drawn as tall boxes on the second MultiMesh, with box heights.
const TALL_HEIGHTS := {
	"wall": 3.0,
	"tree": 2.4,
	"pillar": 2.6,
	"gate_city": 2.8,
	"market_stall": 1.7,
	"torch": 1.8,
	"vault_door": 2.6, # sealed doors stand in the wall line until opened
}

# Combat/loot feel (REEBOO Stylized VFX sample, MIT — addons/reeboo_vfx).
const VFX_HIT := preload("res://addons/reeboo_vfx/effects/hit_spark.tscn")
const VFX_SLASH := preload("res://addons/reeboo_vfx/effects/slash.tscn")
const VFX_SPARKLE := preload("res://addons/reeboo_vfx/effects/pickup_sparkle.tscn")

## Sound per core fx cue / UI action: the first path that exists plays.
## assets/audio/ui = Kenney Interface Sounds (CC0). assets/audio/rpg =
## Kenney RPG Audio (CC0) once it's in the project; until then combat cues
## with only rpg paths stay silent.
const SFX := {
	"hit": ["res://assets/audio/rpg/knifeSlice.ogg"],
	"crit": ["res://assets/audio/rpg/knifeSlice2.ogg", "res://assets/audio/rpg/knifeSlice.ogg"],
	"kill": ["res://assets/audio/rpg/chop.ogg"],
	"player_hit": ["res://assets/audio/rpg/cloth1.ogg"],
	"pickup": ["res://assets/audio/rpg/handleCoins.ogg", "res://assets/audio/ui/drop_002.wav"],
	"chest": ["res://assets/audio/rpg/metalLatch.ogg", "res://assets/audio/ui/confirmation_002.wav"],
	"brazier": ["res://assets/audio/ui/maximize_006.wav"],
	"waystone": ["res://assets/audio/ui/maximize_006.wav"],
	"unseal": ["res://assets/audio/rpg/doorOpen_1.ogg", "res://assets/audio/ui/bong_001.wav"],
	"level_up": ["res://assets/audio/ui/confirmation_004.wav"],
	"prompt": ["res://assets/audio/ui/question_001.wav"],
	"iron_fortress": ["res://assets/audio/rpg/metalPot1.ogg", "res://assets/audio/ui/maximize_006.wav"],
	"frost_nova": ["res://assets/audio/ui/maximize_006.wav"],
	"shadowstep": ["res://assets/audio/rpg/cloth1.ogg"],
	"town_build": ["res://assets/audio/ui/confirmation_004.wav", "res://assets/audio/rpg/metalPot1.ogg"],
	"town_relocate": ["res://assets/audio/ui/confirmation_002.wav"],
	"town_tier_up": ["res://assets/audio/ui/confirmation_004.wav"],
	"companion": ["res://assets/audio/ui/maximize_006.wav"],
	"companion_hit": ["res://assets/audio/rpg/knifeSlice.ogg"],
	"deathless": ["res://assets/audio/ui/bong_001.wav"],
	"spore_burst": ["res://assets/audio/rpg/cloth1.ogg"],
	"boss_roar": ["res://assets/audio/ui/bong_001.wav"],
	"haste": ["res://assets/audio/ui/maximize_006.wav"],
	"heal": ["res://assets/audio/ui/confirmation_002.wav"],
	"mana": ["res://assets/audio/ui/maximize_006.wav"],
	"cleave": ["res://assets/audio/rpg/knifeSlice2.ogg", "res://assets/audio/rpg/knifeSlice.ogg"],
	"shield_bash": ["res://assets/audio/rpg/metalPot1.ogg"],
	"ember_lance": ["res://assets/audio/rpg/chop.ogg"],
	"venom_tip": ["res://assets/audio/rpg/knifeSlice.ogg"],
	"executioners_mark": ["res://assets/audio/ui/bong_001.wav"],
	"windup": ["res://assets/audio/ui/question_001.wav"],
	"shop_buy": ["res://assets/audio/rpg/handleCoins.ogg"],
	"shop_sell": ["res://assets/audio/rpg/handleCoins.ogg"],
	"temper": ["res://assets/audio/rpg/metalPot1.ogg"],
	"ui_click": ["res://assets/audio/ui/click_001.wav"],
}
const UI_BUS_CUES := [
	"ui_click", "prompt", "level_up", "town_build", "town_relocate", "town_tier_up",
]
const STEP_SFX := [
	"res://assets/audio/rpg/footstep00.ogg", "res://assets/audio/rpg/footstep01.ogg",
	"res://assets/audio/rpg/footstep02.ogg", "res://assets/audio/rpg/footstep03.ogg",
]
const PORTRAITS := {
	"bram": "res://assets/portraits/portrait_bram_1794634617902.jpg",
	"corvus": "res://assets/portraits/portrait_corvus_1794537785514.jpg",
	"darek": "res://assets/portraits/portrait_darek_1794634620253.jpg",
	"halda": "res://assets/portraits/portrait_halda_1794634618989.jpg",
	"kaelen": "res://assets/portraits/portrait_kaelen_1794537786190.jpg",
	"lyra": "res://assets/portraits/portrait_lyra_1794537782827.jpg",
	"mira": "res://assets/portraits/portrait_mira_1794537782634.jpg",
	"orin": "res://assets/portraits/portrait_orin_1794537785766.jpg",
	"rowan": "res://assets/portraits/portrait_rowan_1794634591930.jpg",
	"sylva": "res://assets/portraits/portrait_sylva_1794634618311.jpg",
	"torin": "res://assets/portraits/portrait_torin_1794537782658.jpg",
	"vance": "res://assets/portraits/portrait_vance_1794537783424.jpg",
	"vex": "res://assets/portraits/portrait_vex_1794537783530.jpg",
}
const SFX_VOICES := 6
const SLASH_SCALE := 0.55 # slash.tscn spans ~3 units; tiles are 1
const SPARKLE_SECONDS := 0.8

var session: ElfStorySession
var state: Dictionary = {}

var current_zone_id := ""
var current_build_key := ""
var grass_zone := false # floor tiles take Grass.GROUND under the meadow # zone id + town JSON; a change rebuilds terrain/landmarks

var terrain_root: Node3D
var cutaway_mat: ShaderMaterial # tall-tile material; player/camera fed each frame
var landmarks_root: Node3D
var forge_lights: Array = []
var _flicker_t := 0.0
var entities_root: Node3D
var fx_root: Node3D
var sfx_players: Array = []
var sfx_next := 0
var sfx_cache := {} # path -> AudioStream (or null when missing)

var player_node: Node3D
var entity_nodes: Dictionary = {} # key -> Node3D
var entity_targets: Dictionary = {} # Node3D -> Vector3 (lerp goal)
var entity_hp: Dictionary = {} # key -> hp in the last snapshot
var entities_zone := ""
var dying: Dictionary = {} # "x,y" -> Node3D removed from the snapshot, awaiting its kill cue
var pending_numbers: Dictionary = {} # "x,y" -> damage taken this action
var cue_queue: Array = [] # [{"t": seconds until play, "cue": Dictionary}]
const CUE_STAGGER := 0.11 # gap between consecutive blows in one turn
const Juice := preload("res://juice.gd")
var juice: Juice

var cam_yaw := 0.0 # radians, snapped to 90-degree steps by [ and ]
var chase_mode := false # false = Overhead Tactical, true = Chase (V toggles)
var cam_zoom := 1.0 # mouse wheel / - = ; scales the overhead offset
const CAM_ZOOM_MIN := 0.65
const CAM_ZOOM_MAX := 1.7
var camera_snapped := false

var move_timer := 0.0

@onready var camera_rig: Node3D = $CameraRig
@onready var camera: Camera3D = $CameraRig/Camera3D
@onready var sun: DirectionalLight3D = $DirectionalLight3D

# UI (all built in code, see build_ui)
var hud_panel: PanelContainer
var hud_title: Label
var hud_body: Label
var log_panel: PanelContainer
var log_label: RichTextLabel
var hotbar_panel: PanelContainer
var town_screen: TownScreen
var quest_panel: PanelContainer
var quest_box: VBoxContainer
var dialogue_panel: PanelContainer
var dialogue_label: Label
var dialogue_choices: VBoxContainer
var merchant_panel: PanelContainer
var merchant_title: Label
var merchant_rows: VBoxContainer
var current_merchant_id := ""
var hotbar_box: HBoxContainer
var skills_panel: PanelContainer
var skills_box: VBoxContainer
var aim_marker: MeshInstance3D
var telegraph_root: Node3D
var prompt_open := false
var fog := FogOfWar.new()
var fog_mats: Array[ShaderMaterial] = []
# Terrain is resent only when it changes; the last copy lives here.
var terrain_zone := ""
var terrain_rev := -1
var terrain_tiles: Array = []
var terrain_used: Array = []
var terrain_labels: Dictionary = {}
var ui_audio: AudioStreamPlayer
var music_player: AudioStreamPlayer
var current_music_key := ""
var player_torch: OmniLight3D
var dungeon_look := DungeonLook.new()
var action_bar_panel: PanelContainer
var prompt_pill_panel: PanelContainer
var prompt_pill_label: Label
var dialogue_portrait: TextureRect
var dialogue_speaker_label: Label
var _dialogue_choice_ids: Array[String] = []
var minimap_panel: PanelContainer
var minimap_view: MinimapView
var minimap_enabled := true
var death_panel: PanelContainer
var death_label: Label
var pack_screen: PackScreen
var journal_screen: JournalScreen
var pause_menu: PauseMenu
var ending_screen: EndingScreen
var hp_bar: ProgressBar
var mp_bar: ProgressBar
var xp_bar: ProgressBar
var hp_text: Label
var mp_text: Label
var companion_bar: ProgressBar
var companion_text: Label
var auto_kind := "" # "", "explore" or "travel": walking on its own
var auto_goal := Vector2i.ZERO
var pad_move := Vector2i.ZERO
var _last_hotbar := ""
var _last_quests := ""
var _look_armed := false
var look_marker: MeshInstance3D
var look_panel: PanelContainer
var look_label: Label
var _telegraph_pool: Array[MeshInstance3D] = []
var _shared_res := {} # meshes and materials every actor can share
var _aabb_cache := {} # figure stem -> AABB
const TitleScreen := preload("res://title_screen.gd")
var title_screen: TitleScreen = null # full-screen title (title_screen.gd); null once a game is picked
var active_slot := 1 # save slot (1-3) autosave writes to
var save_dir_override := "" # dev: --elfstory-save-dir=<abs path>
var saving_enabled := true # off in --elfstory-capture smoke runs
var actions_since_save := 0
const AUTOSAVE_EVERY := 25 # forwarded actions between autosaves


func _exit_tree() -> void:
	UiKit.on_click = Callable()


func _ready() -> void:
	GameSettings.load_once()
	get_window().min_size = Vector2i(1024, 600)
	sun.rotation_degrees = Vector3(-26.0, -45.0, 0.0) # golden hour: low western sun

	terrain_root = Node3D.new()
	terrain_root.name = "Terrain"
	add_child(terrain_root)
	landmarks_root = Node3D.new()
	landmarks_root.name = "Landmarks"
	add_child(landmarks_root)
	entities_root = Node3D.new()
	entities_root.name = "Entities"
	add_child(entities_root)
	juice = Juice.new()
	juice.name = "Juice"
	add_child(juice)
	fx_root = Node3D.new()
	fx_root.name = "FX"
	add_child(fx_root)
	telegraph_root = Node3D.new()
	telegraph_root.name = "Telegraphs"
	add_child(telegraph_root)
	aim_marker = make_tile_marker(Color(1.0, 0.85, 0.25, 0.75), 0.06)
	aim_marker.visible = false
	add_child(aim_marker)
	look_marker = make_tile_marker(Color(0.86, 0.68, 0.26, 0.45), 0.04)
	look_marker.visible = false
	add_child(look_marker)
	for i: int in SFX_VOICES:
		var ap := AudioStreamPlayer.new()
		ap.bus = &"SFX"
		add_child(ap)
		sfx_players.append(ap)
	ui_audio = AudioStreamPlayer.new()
	ui_audio.bus = &"UI"
	add_child(ui_audio)
	music_player = AudioStreamPlayer.new()
	music_player.bus = &"Music"
	music_player.volume_db = -10.0
	music_player.finished.connect(func() -> void:
		if music_player.stream != null:
			music_player.play())
	add_child(music_player)
	player_torch = OmniLight3D.new()
	player_torch.light_color = Color(1.0, 0.72, 0.38)
	player_torch.light_energy = 2.4
	player_torch.omni_range = 8.5
	player_torch.omni_attenuation = 1.4
	player_torch.visible = false
	add_child(player_torch)
	dungeon_look.setup(self)
	UiKit.on_click = func() -> void: play_sfx("ui_click")

	session = ElfStorySession.new()
	build_ui()
	build_screens()
	session.new_game("Garth", "Vanguard", 20261120)
	DevCheats.wire(self) # dev console cheats (debug builds)
	var force_title := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--elfstory-capture="):
			saving_enabled = false # smoke runs never touch the player's save
		elif arg == "--elfstory-show-title":
			force_title = true # dev: capture the title screen
		elif arg.begins_with("--elfstory-save-dir="):
			save_dir_override = arg.trim_prefix("--elfstory-save-dir=")
	refresh()
	if saving_enabled or force_title:
		show_title()
	_warm_enemy_figures()
	_warm_dungeon_look()
	_maybe_smoke_capture()


## Smoke test for exported builds: `ElfStory -- --elfstory-capture=/abs/shot.png`
## renders ~2 s of Oakhaven, saves the frame and quits. No effect otherwise.
func _maybe_smoke_capture() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--elfstory-capture="):
			var path := arg.trim_prefix("--elfstory-capture=")
			# Dev-only framing for captures: --elfstory-warp=<zone>[,x,y]
			# (debug builds) and --elfstory-chase for the chase camera.
			for a: String in OS.get_cmdline_user_args():
				if a == "--elfstory-chase":
					chase_mode = true
				elif a.begins_with("--elfstory-warp=") and session.has_method("debug_warp"):
					var parts := a.trim_prefix("--elfstory-warp=").split(",")
					var wx := int(parts[1]) if parts.size() > 2 else -1
					var wy := int(parts[2]) if parts.size() > 2 else -1
					session.call("debug_warp", parts[0], wx, wy)
					camera_snapped = false
					refresh()
				elif a.begins_with("--elfstory-demo-town=") and session.has_method("debug_set_town"):
					var parts := a.trim_prefix("--elfstory-demo-town=").split(",")
					var arg_v := int(parts[0])
					var tier_pops: Array[int] = [12, 22, 38, 58]
					var pop: int = tier_pops[arg_v] if (arg_v >= 0 and arg_v <= 3) else arg_v
					var lot := parts[1] if parts.size() > 1 else ""
					session.call("debug_set_town", pop, lot)
					refresh()
				elif a == "--elfstory-unlit":
					_apply_unlit_capture_mode()
				elif a.begins_with("--elfstory-screen="):
					_open_screen_for_capture(a.trim_prefix("--elfstory-screen="))
			await get_tree().create_timer(2.0).timeout
			await RenderingServer.frame_post_draw
			var err := get_viewport().get_texture().get_image().save_png(path)
			print("ELFSTORY_CAPTURE ", path, " err=", err)
			get_tree().quit(0 if err == OK else 1)
			return


# ---------------------------------------------------------------------------
# Snapshot refresh + bridge events
# ---------------------------------------------------------------------------

## Re-fetch the snapshot and sync every view. Terrain/landmarks rebuild only
## when the zone or the town state changed (placements depend on both);
## entities and panels refresh every time.
func refresh() -> void:
	var parsed: Variant = JSON.parse_string(session.snapshot_json(terrain_zone, terrain_rev))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("zone"):
		push_warning("ElfStory: snapshot did not parse")
		return
	state = parsed as Dictionary
	_restore_terrain(state["zone"] as Dictionary)

	update_hud()
	update_log()
	rebuild_quest_tracker()
	update_prompt_pill()
	if minimap_view != null:
		minimap_view.update_map(state["zone"] as Dictionary, state["player"] as Dictionary)

	var zone: Dictionary = state["zone"]
	var zid := str(zone["id"])
	# Out in the Vale the land is known ground; only who walks it is hidden.
	fog.update(zone.get("sight", []) as Array, zid != current_zone_id, 0.72 if zid == "overworld" else 0.0)
	# tileRev bumps when a tile changes in place (vault unsealed, chest
	# looted, waystone attuned), so terrain rebuilds for those too.
	var build_key := "%s|%s|%s" % [zid, JSON.stringify(state.get("town", {})), str(zone.get("tileRev", 0))]
	if zid != current_zone_id or build_key != current_build_key:
		current_zone_id = zid
		current_build_key = build_key
		rebuild_world()
	elif fog.texture != null:
		_bind_fog()
	dungeon_look.update_sight(zone)
	refresh_entities()
	actions_since_save += 1
	if actions_since_save >= AUTOSAVE_EVERY:
		autosave()
	update_combat_overlays()
	update_hotbar()
	if skills_panel.visible:
		rebuild_skills_panel()
	play_fx()
	if _as_bool(state.get("endingPending", false)) and title_screen == null and not ending_screen.visible:
		auto_kind = ""
		session.acknowledge_ending()
		ending_screen.open()
		autosave()
	_sync_chrome()


## Put the cached terrain back into a snapshot that left it out, or cache new terrain.
func _restore_terrain(zone: Dictionary) -> void:
	if zone.has("tiles"):
		terrain_zone = str(zone["id"])
		terrain_rev = _as_int(zone.get("tileRev", 0))
		terrain_tiles = zone["tiles"] as Array
		terrain_used = zone.get("usedTiles", []) as Array
		var lbl_v: Variant = zone.get("tileLabels", {})
		terrain_labels = lbl_v as Dictionary if lbl_v is Dictionary else {}
	else:
		zone["tiles"] = terrain_tiles
		zone["usedTiles"] = terrain_used
		zone["tileLabels"] = terrain_labels


func _bind_fog() -> void:
	var on := not _as_bool((state["zone"] as Dictionary).get("isTown", false))
	for m: ShaderMaterial in fog_mats:
		fog.bind(m, on)


## Bridge events are plain strings; panels are the only side effects here —
## the snapshot refresh that follows every action shows the consequences.
func handle_event(ev: String) -> void:
	if ev != "none":
		auto_kind = "" # anything notable stops walking on its own
	if ev.begins_with("zone_changed:") or ev == "player_died":
		autosave()
	if ev == "player_died":
		_show_death_summary()
	if ev.begins_with("dialogue:"):
		open_dialogue(ev.trim_prefix("dialogue:"))
	elif ev.begins_with("prompt:"):
		play_sfx("prompt")
		render_prompt()
	elif ev.begins_with("merchant:"):
		open_merchant(ev.trim_prefix("merchant:"))
	# "zone_changed:<id>"  -> refresh() rebuilds on the zone-id change.
	# "player_died"        -> the core already woke the player in Oakhaven;
	#                         refresh() shows the new zone + the death log line.
	# "level_up:<n>"       -> HUD/log in the fresh snapshot tell the story.
	# "none"               -> nothing to do.


func do_move(screen_dir: Vector2i) -> void:
	var world_dir := screen_dir_to_world(screen_dir)
	if world_dir == Vector2i.ZERO:
		return
	var before: Dictionary = state.get("player", {})
	var ev: String = session.move_player(world_dir.x, world_dir.y)
	handle_event(ev)
	refresh()
	var after: Dictionary = state.get("player", {})
	if _as_int(after.get("x", 0)) != _as_int(before.get("x", 0)) or _as_int(after.get("y", 0)) != _as_int(before.get("y", 0)):
		play_step()


func do_interact() -> void:
	var ev: String = session.interact()
	handle_event(ev)
	refresh()


## Convert a screen-space step (x = right, y = up/away from camera) into a
## world tile step, honouring the quarter-turn camera yaw. Yaw is always a
## multiple of 90 degrees, so the result is axis- or diagonal-aligned.
func screen_dir_to_world(sd: Vector2i) -> Vector2i:
	var offset := cam_offset()
	var rotated := offset.rotated(Vector3.UP, cam_yaw)
	var fwd := Vector2(-rotated.x, -rotated.z).normalized() # away from camera, tile (x, y)
	var right := Vector2(-fwd.y, fwd.x) # screen right, tile (x, y)
	var w := right * float(sd.x) + fwd * float(sd.y)
	return Vector2i(roundi(w.x), roundi(w.y))


# ---------------------------------------------------------------------------
# World building: terrain MultiMeshes, water, landmark .glb placements
# ---------------------------------------------------------------------------

## Per-zone light mood (the report's "per-biome LUT + fog"): golden hour
## above ground, cooler and dimmer below, tinted per side branch.
## [sun colour, sun energy, sun pitch, ambient colour, ambient energy, fog colour, fog density,
##  floor colour, wall colour] (null = keep tile_color's default)
var mood_floor: Variant = null
var mood_wall: Variant = null
const ZONE_MOODS := {
	"surface": [Color(1.0, 0.78, 0.56), 1.9, -26.0, Color(0.56, 0.66, 0.86), 0.55, Color(0.94, 0.74, 0.58), 0.0012, null, null],
	"highspire": [Color(0.86, 0.90, 1.0), 1.65, -34.0, Color(0.48, 0.56, 0.78), 0.62, Color(0.68, 0.74, 0.88), 0.0020, Color(0.54, 0.56, 0.62), Color(0.42, 0.44, 0.52)],
	"thornwick": [Color(0.76, 0.92, 0.78), 1.35, -32.0, Color(0.32, 0.48, 0.44), 0.68, Color(0.24, 0.36, 0.32), 0.0065, Color(0.30, 0.38, 0.28), Color(0.24, 0.28, 0.24)],
	"cinderwatch": [Color(1.0, 0.62, 0.38), 1.60, -28.0, Color(0.46, 0.30, 0.28), 0.60, Color(0.42, 0.24, 0.20), 0.0045, Color(0.36, 0.30, 0.28), Color(0.26, 0.22, 0.24)],
	"dungeon": [Color(0.76, 0.80, 0.96), 0.82, -52.0, Color(0.36, 0.42, 0.58), 0.62, Color(0.16, 0.18, 0.26), 0.011, Color(0.36, 0.37, 0.34), Color(0.30, 0.29, 0.33)],
	"barrow": [Color(0.86, 0.80, 0.70), 0.78, -55.0, Color(0.38, 0.36, 0.42), 0.62, Color(0.18, 0.16, 0.18), 0.013, Color(0.42, 0.36, 0.28), Color(0.34, 0.30, 0.26)],
	"mire": [Color(0.80, 0.95, 0.78), 0.84, -50.0, Color(0.32, 0.48, 0.44), 0.68, Color(0.14, 0.24, 0.20), 0.015, Color(0.26, 0.42, 0.24), Color(0.22, 0.27, 0.24)],
	"frost": [Color(0.82, 0.92, 1.0), 1.10, -48.0, Color(0.48, 0.60, 0.84), 0.75, Color(0.50, 0.62, 0.78), 0.006, Color(0.62, 0.68, 0.74), Color(0.42, 0.48, 0.58)],
}
const MUSIC_TRACKS := {
	"town": "res://assets/audio/music/oakhaven_theme.ogg",
	"vale": "res://assets/audio/music/silverwood_theme.ogg",
	"dungeon": "res://assets/audio/music/reliquary_theme.ogg",
}


func apply_zone_mood(zone_id: String) -> void:
	var key := "surface"
	if ZONE_MOODS.has(zone_id):
		key = zone_id
	else:
		for k: String in ["dungeon", "barrow", "mire", "frost"]:
			if zone_id.begins_with(k + "_"):
				key = k
	var m: Array = ZONE_MOODS[key]
	sun.light_color = m[0] as Color
	sun.light_energy = _as_float(m[1], 1.0)
	sun.rotation_degrees = Vector3(_as_float(m[2], -45.0), -45.0, 0.0)
	var we: WorldEnvironment = $WorldEnvironment as WorldEnvironment
	var env: Environment = we.environment
	env.ambient_light_color = m[3] as Color
	env.ambient_light_energy = _as_float(m[4], 0.5)
	env.fog_light_color = m[5] as Color
	env.fog_density = _as_float(m[6], 0.001)
	mood_floor = m[7]
	mood_wall = m[8]
	# Underground there is no sky to see past the edge of the known floor.
	var is_outdoor := key in ["surface", "highspire", "thornwick", "cinderwatch"]
	env.background_mode = Environment.BG_SKY if is_outdoor else Environment.BG_COLOR
	env.background_color = (m[5] as Color).darkened(0.72)
	if player_torch != null:
		player_torch.visible = not is_outdoor
		if dungeon_look.root != null:
			dungeon_look.apply_env(zone_id, env, sun, player_torch)
	if DungeonLook.applies(zone_id):
		mood_floor = DungeonLook.floor_color(zone_id)
		mood_wall = DungeonLook.wall_color(zone_id)
	_sync_music(zone_id)


func _sync_music(zone_id: String) -> void:
	if music_player == null:
		return
	var mkey := "dungeon"
	if zone_id in ["oakhaven", "highspire", "thornwick", "cinderwatch"]:
		mkey = "town"
	elif zone_id == "overworld":
		mkey = "vale"
	if mkey == current_music_key:
		return
	var path := str(MUSIC_TRACKS.get(mkey, ""))
	if path == "" or not ResourceLoader.exists(path):
		return
	var stream := load(path) as AudioStream
	if stream == null:
		return
	current_music_key = mkey
	music_player.stream = stream
	music_player.play()


func rebuild_world() -> void:
	var zone_obj: Dictionary = state["zone"]
	apply_zone_mood(str(zone_obj["id"]))
	clear_children(terrain_root)
	clear_children(landmarks_root)
	cutaway_mat = null
	fog_mats.clear()
	forge_lights.clear() # the lights were children of landmarks_root (freed above)

	var zone: Dictionary = state["zone"]
	var tiles: Array = zone["tiles"]
	var is_town := _as_bool(zone.get("isTown", false))
	var placements := fetch_placements()

	# GUARDRAIL: tiles under a placed model's hideTerrainFootprint are never
	# drawn — the .glb owns that ground, and camera cutaways must not bring
	# the tiles back. Keyed "x,y" in tile coords (footprint z == tile y).
	var covered := {}
	if str(zone["id"]) == "oakhaven":
		for p_var: Variant in placements:
			var p: Dictionary = p_var as Dictionary
			# Rebuilt and grown structures stand on the town's own ground.
			if p.has("hideTerrainFootprint") and (str(p["id"]).begins_with("landmark:") or str(p["id"]).begins_with("prop:")):
				var f: Dictionary = p["hideTerrainFootprint"]
				for tx: int in range(_as_int(f["minX"]), _as_int(f["maxX"]) + 1):
					for tz: int in range(_as_int(f["minZ"]), _as_int(f["maxZ"]) + 1):
						covered["%d,%d" % [tx, tz]] = true

	var used := {}
	for u_var: Variant in (zone.get("usedTiles", []) as Array):
		var u: Array = u_var as Array
		used["%d,%d" % [_as_int(u[0]), _as_int(u[1])]] = true

	var zid := str(zone["id"])
	var is_oakhaven := zid == "oakhaven"
	grass_zone = GRASS_ZONES.has(zid)
	var flat_items: Array = []
	var tall_items: Array = []
	var trees: Array[Vector2i] = []
	for y: int in tiles.size():
		var row: Array = tiles[y]
		for x: int in row.size():
			if covered.has("%d,%d" % [x, y]):
				continue
			var kind := str(row[x])
			var item := {"x": x, "y": y, "kind": kind, "used": used.has("%d,%d" % [x, y])}
			# Pitch C Oakhaven replaces tall box-soup props with handcrafted diorama geometry.
			if is_oakhaven and kind in ["tree", "market_stall", "torch", "pillar", "gate_city"]:
				var base_kind := "road" if kind == "gate_city" else "floor"
				flat_items.append({"x": x, "y": y, "kind": base_kind, "used": false})
			elif kind == "tree":
				flat_items.append({"x": x, "y": y, "kind": "floor", "used": false})
				trees.append(Vector2i(x, y))
			elif uses_prop_model(kind, zid):
				flat_items.append({"x": x, "y": y, "kind": "floor", "used": false})
			elif kind in ["chest", "brazier", "waystone"]:
				flat_items.append({"x": x, "y": y, "kind": "floor", "used": false})
			elif TALL_HEIGHTS.has(kind):
				tall_items.append(item)
			else:
				flat_items.append(item)

	# Lit dungeon floors get built-stone shape (DungeonShape): extra
	# instances in the same two MultiMeshes, so no new draw calls.
	var shape := {}
	if DungeonLook.applies(zid) and not is_town:
		shape = DungeonShape.pieces(tiles, TALL_HEIGHTS, DungeonLook.wall_color(zid), DungeonLook.theme_for(zid), DungeonLook.look(zid)["flame"] as Color)
	var flat_mm := make_multimesh(flat_items, false, is_town, zid, shape)
	if flat_mm != null:
		if DungeonLook.applies(zid):
			flat_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF # the ground casts nothing visible
		terrain_root.add_child(flat_mm)
	var tall_mm := make_multimesh(tall_items, true, is_town, zid, shape)
	if tall_mm != null:
		terrain_root.add_child(tall_mm)

	for grove: MultiMeshInstance3D in WorldProps.trees(trees):
		terrain_root.add_child(grove)
		fog_mats.append(grove.material_override as ShaderMaterial)
	var grass_skip := covered.duplicate()
	if is_oakhaven:
		for y: int in tiles.size():
			var row: Array = tiles[y]
			for x: int in row.size():
				var k := str(row[x])
				if OakhavenDiorama.is_in_sinkhole(x, y) or k in ["tree", "shrine", "herb_node", "market_stall", "torch", "pillar", "chasm"]:
					grass_skip["%d,%d" % [x, y]] = true
		for p_var: Variant in placements:
			var p: Dictionary = p_var as Dictionary
			var pid := str(p.get("id", ""))
			if str(p.get("url", "")).begins_with("procedural://") or pid.begins_with("major:") or pid.begins_with("growth:"):
				var hw := _as_float(p.get("targetWidthTiles", 2.0), 2.0) * 0.5
				var px := _as_float(p.get("x", 0.0))
				var pz := _as_float(p.get("z", 0.0))
				for tx: int in range(floori(px - hw - 0.5), ceili(px + hw + 0.5) + 1):
					for tz: int in range(floori(pz - hw - 0.5), ceili(pz + hw + 0.5) + 1):
						if absf(float(tx) - px) < hw + 0.4 and absf(float(tz) - pz) < hw + 0.4:
							grass_skip["%d,%d" % [tx, tz]] = true

	build_water(tiles, is_town, covered)
	if zid == "overworld":
		_build_overworld_signs(tiles, zone)
	if grass_zone:
		var grass := Grass.build(tiles, grass_skip)
		if grass != null:
			terrain_root.add_child(grass)
			_collect_fog_mats(grass)
	# Placements are the Oakhaven town-lot models; anywhere else they'd
	# draw the town's buildings at their Oakhaven tile coordinates.
	if is_oakhaven:
		build_landmarks(placements)
		var oak_scene := town_scene("res://assets/models/oakhaven_oak.glb")
		var plat_scene := town_scene("res://assets/models/oakhaven_platypus.glb")
		OakhavenDiorama.build(landmarks_root, tiles, oak_scene, plat_scene, forge_lights)
	_build_story_props(zone)
	dungeon_look.build(tiles, zid)
	_bind_fog()


func _collect_fog_mats(n: Node) -> void:
	if n is MultiMeshInstance3D and (n as MultiMeshInstance3D).material_override is ShaderMaterial:
		fog_mats.append((n as MultiMeshInstance3D).material_override as ShaderMaterial)
	for c: Node in n.get_children():
		_collect_fog_mats(c)


## Things worth walking to stand up from the floor and glow a little. Built once
## per terrain change; hidden with the fog like everything else.
const STORY_PROPS := {
	"lore_tablet": [Color(0.55, 0.62, 0.72), Vector3(0.5, 0.9, 0.16), Color(0.45, 0.7, 1.0)],
	"contraband_cache": [Color(0.36, 0.24, 0.14), Vector3(0.6, 0.42, 0.44), Color(1.0, 0.7, 0.25)],
	"whispering_bell": [Color(0.72, 0.5, 0.2), Vector3(0.46, 0.6, 0.46), Color(1.0, 0.55, 0.2)],
	"forgotten_forge": [Color(0.22, 0.2, 0.22), Vector3(0.72, 0.6, 0.5), Color(1.0, 0.42, 0.12)],
	"cursed_altar": [Color(0.2, 0.12, 0.2), Vector3(0.8, 0.7, 0.5), Color(0.85, 0.15, 0.3)],
}
var story_props: Dictionary = {} # Vector2i -> Node3D

## Sculpted dungeon props (TRELLIS miniatures, docs/asset-gate/props-2026-12-01)
## that replace the box stand-ins outside Oakhaven: kind -> [stem, height in
## tiles, glow colour while unspent or null]. A missing .glb falls back to the box.
const PROP_DIR := "res://assets/models/props/"
const PROP_MODELS := {
	"chest": ["prop_chest", 0.62, null],
	"waystone": ["prop_waystone", 1.25, Color(0.45, 0.78, 1.0)],
	"lore_tablet": ["prop_lore_tablet", 1.0, Color(0.45, 0.7, 1.0)],
	"forgotten_forge": ["prop_forgotten_forge", 1.25, Color(1.0, 0.42, 0.12)],
	"cursed_altar": ["prop_cursed_altar", 1.22, Color(0.85, 0.15, 0.3)],
	"shrine": ["prop_shrine", 1.3, Color(0.4, 0.65, 1.0)],
	"herb_node": ["prop_herb_node", 0.7, null],
	"pillar": ["prop_pillar", 1.7, null],
}
var _prop_cache := {} # stem -> PackedScene (or null when missing)


## True when `kind` draws as a sculpted prop in this zone.
func uses_prop_model(kind: String, zone_id: String) -> bool:
	return zone_id != "oakhaven" and prop_scene(kind) != null


func prop_scene(kind: String) -> PackedScene:
	if not PROP_MODELS.has(kind):
		return null
	var stem := str((PROP_MODELS[kind] as Array)[0])
	if not _prop_cache.has(stem):
		var path := PROP_DIR + stem + ".glb"
		if not ResourceLoader.exists(path):
			_prop_cache[stem] = null
		elif ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_prop_cache[stem] = ResourceLoader.load_threaded_get(path)
		else:
			# load() joins the title warmup when that request is still running.
			_prop_cache[stem] = load(path)
	return _prop_cache[stem] as PackedScene


## The sculpted prop for `kind`, standing on the tile, fitted to its height
## and to 0.9 of a tile across. Spent props are dimmed and lose their glow.
func make_prop_model(kind: String, spent: bool) -> Node3D:
	var packed := prop_scene(kind)
	if packed == null:
		return null
	var def: Array = PROP_MODELS[kind]
	var root := Node3D.new()
	var model: Node3D = packed.instantiate() as Node3D
	var stem := str(def[0])
	if not _aabb_cache.has(stem):
		_aabb_cache[stem] = scene_aabb(model)
	var aabb: AABB = _aabb_cache[stem]
	if aabb.size.y > 0.001:
		var s := minf(_as_float(def[1], 1.0) / aabb.size.y, 0.9 / maxf(maxf(aabb.size.x, aabb.size.z), 0.001))
		model.scale = Vector3.ONE * s
		var c := aabb.get_center()
		model.position = Vector3(-c.x * s, -aabb.position.y * s, -c.z * s)
	root.add_child(model)
	if spent:
		var dim := StandardMaterial3D.new()
		dim.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		dim.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		dim.albedo_color = Color(0.0, 0.0, 0.0, 0.45)
		_overlay_meshes(model, dim)
	elif def[2] is Color:
		var light := OmniLight3D.new()
		light.light_color = def[2] as Color
		light.light_energy = 0.9
		light.omni_range = 2.6
		light.position.y = _as_float(def[1], 1.0) + 0.3
		light.distance_fade_enabled = true
		light.distance_fade_begin = 22.0
		root.add_child(light)
	return root


func _overlay_meshes(n: Node, mat: Material) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).material_overlay = mat
	for c: Node in n.get_children():
		_overlay_meshes(c, mat)


func _build_overworld_signs(tiles: Array, zone: Dictionary) -> void:
	var labels_v: Variant = zone.get("tileLabels")
	if not (labels_v is Dictionary):
		return
	var labels: Dictionary = labels_v
	for y: int in tiles.size():
		var row: Array = tiles[y]
		for x: int in row.size():
			var kind := str(row[x])
			if kind != "gate_city" and kind != "stairs_down":
				continue
			var key := "%d,%d" % [x, y]
			if not labels.has(key):
				continue
			var lbl := Label3D.new()
			lbl.text = str(labels[key])
			lbl.font_size = 38
			lbl.pixel_size = 0.0065
			lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			lbl.modulate = Color(1.0, 0.90, 0.56) if kind == "gate_city" else Color(0.75, 0.90, 1.0)
			lbl.outline_size = 8
			lbl.outline_modulate = Color(0.06, 0.05, 0.04)
			lbl.position = Vector3(float(x), 3.2 if kind == "gate_city" else 1.8, float(y))
			landmarks_root.add_child(lbl)


func _build_story_props(zone: Dictionary) -> void:
	story_props.clear()
	var tiles: Array = zone["tiles"]
	var zid := str(zone["id"])
	var used := {}
	for u_var: Variant in (zone.get("usedTiles", []) as Array):
		var u: Array = u_var as Array
		used[Vector2i(_as_int(u[0]), _as_int(u[1]))] = true
	for y: int in tiles.size():
		var row: Array = tiles[y]
		for x: int in row.size():
			var kind := str(row[x])
			if uses_prop_model(kind, zid):
				var at := Vector2i(x, y)
				var sculpt := make_prop_model(kind, used.has(at) and kind != "lore_tablet")
				sculpt.position = Vector3(float(x), 0.0, float(y))
				landmarks_root.add_child(sculpt)
				story_props[at] = sculpt
				continue
			if kind in ["chest", "brazier", "waystone"]:
				var prop := WorldProps.make(kind, used.has(Vector2i(x, y)))
				prop.position = Vector3(float(x), 0.0, float(y))
				landmarks_root.add_child(prop)
				story_props[Vector2i(x, y)] = prop
				continue
			if not STORY_PROPS.has(kind):
				continue
			var def: Array = STORY_PROPS[kind]
			var spent := used.has(Vector2i(x, y)) and kind != "lore_tablet"
			var node := Node3D.new()
			node.position = Vector3(float(x), 0.0, float(y))
			var size := def[1] as Vector3
			var glow := def[2] as Color
			var mi := MeshInstance3D.new()
			var box := BoxMesh.new()
			box.size = size
			mi.mesh = box
			mi.position.y = size.y * 0.5
			var mat := StandardMaterial3D.new()
			mat.albedo_color = (def[0] as Color).darkened(0.35 if spent else 0.0)
			mat.roughness = 0.8
			if not spent:
				mat.emission_enabled = true
				mat.emission = glow
				mat.emission_energy_multiplier = 0.25
			mi.material_override = mat
			node.add_child(mi)
			if not spent:
				var light := OmniLight3D.new()
				light.light_color = glow
				light.light_energy = 0.9
				light.omni_range = 2.6
				light.position.y = size.y + 0.3
				light.distance_fade_enabled = true
				light.distance_fade_begin = 22.0
				node.add_child(light)
			landmarks_root.add_child(node)
			story_props[Vector2i(x, y)] = node


func _sight_at(x: int, y: int) -> int:
	var rows: Array = (state["zone"] as Dictionary).get("sight", []) as Array
	if y < 0 or y >= rows.size():
		return 2
	var row := str(rows[y])
	return row.unicode_at(x) - 48 if x >= 0 and x < row.length() else 2


func fetch_placements() -> Array:
	var parsed: Variant = JSON.parse_string(session.placements_json())
	if parsed is Array:
		return parsed as Array
	return []


## One MultiMesh of unit boxes. Flat tiles top out at y = 0 (water sits
## lower, chests/fountains sit on top); tall kinds rise from y = -1.
## shape: DungeonShape output for lit dungeon floors ({} elsewhere): wall
## heights vary, boxes sink to DungeonShape.SINK, and its pieces are appended.
func make_multimesh(items: Array, tall: bool, is_town: bool, zone_id: String = "", shape: Dictionary = {}) -> MultiMeshInstance3D:
	if items.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true # r = 1: wall fully enclosed by wall (dark rock cap); g: pond bed; b/a: DungeonDress paint/glow
	var wall_set := {}
	if tall and not is_town:
		for it_var: Variant in items:
			var it: Dictionary = it_var as Dictionary
			if str(it["kind"]) == "wall":
				wall_set["%d,%d" % [_as_int(it["x"]), _as_int(it["y"])]] = true
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	mm.mesh = box
	var extras: Array = (shape.get("tall" if tall else "flat", []) as Array)
	var shaped := not shape.is_empty()
	mm.instance_count = items.size() + extras.size()
	for i: int in items.size():
		var it: Dictionary = items[i] as Dictionary
		var kind := str(it["kind"])
		var h := 1.0
		var bottom := -1.0
		if tall:
			h = _as_float(TALL_HEIGHTS[kind], 1.0)
		else:
			var fb := flat_box(kind)
			h = fb.x
			bottom = fb.y
		# Small gaps between boxes draw the tile grid; meadow floor closes
		# them so the grass reads as one field (Garth, Nov 21).
		var enclosed := 0.0
		var ix := _as_int(it["x"])
		var iy := _as_int(it["y"])
		if wall_set.has("%d,%d" % [ix, iy]):
			enclosed = 1.0
			for oy: int in range(-1, 2):
				for ox: int in range(-1, 2):
					if not wall_set.has("%d,%d" % [ix + ox, iy + oy]):
						enclosed = 0.0
		var elev := OakhavenDiorama.tile_elevation(zone_id, ix, iy)
		# Water beds meet edge to edge. A gap, or a painted rim, reads as a
		# grid through the pond. They must not overlap or the tops z-fight.
		var bed := 1.0 if kind == "water" else 0.0
		var gap := 1.0 if ((grass_zone and kind == "floor") or enclosed > 0.0 or bed > 0.0) else 0.97
		var basis := Basis.from_scale(Vector3(gap, h, gap))
		var c := tile_color(kind, is_town, zone_id, ix, iy)
		if tall and kind == "torch" and DungeonLook.applies(zone_id):
			# A slim stone post; DungeonLook puts the brazier and flame on top.
			h = DungeonLook.POST_HEIGHT
			basis = Basis.from_scale(Vector3(DungeonLook.POST_WIDTH, h, DungeonLook.POST_WIDTH))
			c = DungeonLook.wall_color(zone_id).darkened(0.25)
		elif shaped and kind == "wall":
			# Run from the sink up to this wall's (uneven) top.
			var top := DungeonShape.wall_top(shape["grid"] as Dictionary, ix, iy, shape["by_door"] as Dictionary)
			bottom = DungeonShape.SINK
			h = top - bottom
			basis = Basis.from_scale(Vector3(gap, h, gap))
		elif shaped and not tall and kind != "water" and is_equal_approx(bottom, -1.0):
			# Floor tops stay at 0; the side runs down into the dark.
			h -= DungeonShape.SINK + 1.0
			bottom = DungeonShape.SINK
			basis = Basis.from_scale(Vector3(gap, h, gap))
		var origin := Vector3(float(ix), elev + bottom + h * 0.5, float(iy))
		mm.set_instance_transform(i, Transform3D(basis, origin))
		if _as_bool(it.get("used", false)):
			c = c.darkened(0.45) # looted chest / spent brazier / attuned waystone
		mm.set_instance_color(i, c)
		var fx := Color(enclosed, bed, 0.0, 0.0)
		if not tall and DungeonLook.applies(zone_id) and HAZARD_FX.has(kind):
			fx.b = HAZARD_FX[kind] as float # tile.gdshader draws the hazard's animated glow
			fx.a = 1.0
		mm.set_instance_custom_data(i, fx)
	for j: int in extras.size():
		var e: Array = extras[j] as Array
		var k := items.size() + j
		mm.set_instance_transform(k, e[0] as Transform3D)
		mm.set_instance_color(k, e[1] as Color)
		# DungeonDress pieces carry their own (painted / glow) custom data.
		mm.set_instance_custom_data(k, e[2] as Color if e.size() > 2 else Color(0.0, 0.0, 0.0, 0.0))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	var mat := ShaderMaterial.new()
	mat.shader = TILE_SHADER
	if DungeonLook.applies(zone_id):
		DungeonLook.apply_stone(mat, tall, zone_id)
	if shaped:
		mat.set_shader_parameter("sink_fade", 1.0)
	if tall:
		mat.set_shader_parameter("courses", 1.0)
		mat.set_shader_parameter("cutaway", 1.0)
		if DungeonLook.applies(zone_id):
			mat.set_shader_parameter("cap_tint", DungeonLook.cap_tint(zone_id))
		cutaway_mat = mat
	fog_mats.append(mat)
	mmi.material_override = mat
	return mmi


## Floor hazards on lit dungeon floors: tile.gdshader effect id (custom data b).
## Spore pools glow and bubble, frost vents breathe cold light, ember crusts
## glow through cracks, shock runes flicker violet. The colour is tile_color.
const HAZARD_FX := {"spore_pool": 2.0, "frost_vent": 3.0, "ember_crust": 4.0, "shock_rune": 5.0}


## (height, bottom) for flat tile kinds.
func flat_box(kind: String) -> Vector2:
	match kind:
		"water":
			return Vector2(0.7, -1.0) # top at -0.3, under the water plane
		"chest":
			return Vector2(0.55, 0.0)
		"fountain":
			return Vector2(0.9, -0.1)
		_:
			return Vector2(1.0, -1.0) # top at 0


func tile_color(kind: String, is_town: bool, zone_id: String = "", tx: int = 0, ty: int = 0) -> Color:
	if kind == "floor" and mood_floor is Color:
		return mood_floor as Color
	if kind == "wall" and mood_wall is Color:
		return mood_wall as Color
	if zone_id == "oakhaven":
		if kind == "chasm":
			return Color(0.08, 0.10, 0.16)
		if kind == "stairs_down":
			return Color(0.24, 0.42, 0.62)
		if kind == "road":
			if OakhavenDiorama.is_in_sinkhole(tx, ty):
				return Color(0.32, 0.36, 0.46)
			if ty == 6 and tx >= 9 and tx <= 17:
				return Color(0.40, 0.27, 0.16) # north trestle bridge planks
			return Color(0.64, 0.51, 0.34)
		if kind == "herb_node":
			return Color(0.24, 0.34, 0.18)
		if kind == "shrine":
			return Color(0.56, 0.53, 0.48)
	match kind:
		"floor":
			if grass_zone:
				return Grass.GROUND
			return Color(0.33, 0.58, 0.27) if is_town else Color(0.34, 0.58, 0.28)
		"road":
			return Color(0.62, 0.48, 0.31)
		"wall":
			return Color(0.25, 0.24, 0.30)
		"water":
			return Color(0.10, 0.28, 0.55)
		"tree":
			return Color(0.16, 0.42, 0.18)
		"pillar", "gate_city":
			return Color(0.55, 0.53, 0.48)
		"chest":
			return Color(0.85, 0.65, 0.20)
		"fountain":
			return Color(0.45, 0.60, 0.72)
		"market_stall":
			return Color(0.60, 0.40, 0.25)
		"torch":
			return Color(0.80, 0.55, 0.25)
		"door":
			return Color(0.45, 0.30, 0.18)
		"stairs_down", "stairs_up":
			return Color(0.50, 0.42, 0.62)
		"shrine", "brazier":
			return Color(0.70, 0.62, 0.40)
		"vault_door":
			return Color(0.62, 0.46, 0.18)
		"waystone":
			return Color(0.30, 0.66, 0.85)
		"trap", "dart_trap":
			return Color(0.55, 0.22, 0.18)
		"spore_pool":
			return Color(0.30, 0.62, 0.26)
		"frost_vent":
			return Color(0.60, 0.80, 0.95)
		"ember_crust":
			return Color(0.72, 0.30, 0.10)
		"shock_rune":
			return Color(0.52, 0.36, 0.82)
		"herb_node":
			return Color(0.70, 0.82, 0.62)
		"lore_tablet", "contraband_cache", "whispering_bell", "forgotten_forge", "cursed_altar":
			return mood_floor as Color if mood_floor is Color else Color(0.40, 0.40, 0.42)
		_:
			return Color(0.50, 0.50, 0.50)


## One quad per water tile (town ponds and Silverwood Vale river).
## The bed under this sheet is flat (see tile.gdshader).
func build_water(tiles: Array, _is_town: bool, covered: Dictionary) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 0
	for y: int in tiles.size():
		var row: Array = tiles[y]
		for x: int in row.size():
			if str(row[x]) != "water" or covered.has("%d,%d" % [x, y]):
				continue
			var x0 := float(x) - 0.5
			var z0 := float(y) - 0.5
			var x1 := float(x) + 0.5
			var z1 := float(y) + 0.5
			_water_tri(st, x0, z0, x1, z0, x1, z1)
			_water_tri(st, x0, z0, x1, z1, x0, z1)
			n += 1
	if n == 0:
		return
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	var sm := ShaderMaterial.new()
	sm.shader = WATER_SHADER
	node.material_override = sm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Bed tops sit at y = -0.3. This is above them and below the pier deck.
	node.position = Vector3(0.0, -0.10, 0.0)
	terrain_root.add_child(node)


func _water_tri(st: SurfaceTool, x0: float, z0: float, x1: float, z1: float, x2: float, z2: float) -> void:
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(x0, z0))
	st.add_vertex(Vector3(x0, 0.0, z0))
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(x1, z1))
	st.add_vertex(Vector3(x1, 0.0, z1))
	st.set_normal(Vector3.UP)
	st.set_uv(Vector2(x2, z2))
	st.add_vertex(Vector3(x2, 0.0, z2))


## Instance each .glb placement (or procedural structure), scaled so its
## footprint spans roughly targetWidthTiles; fall back to a labelled
## placeholder box when a model file is missing.
func build_landmarks(placements: Array) -> void:
	forge_lights.clear()
	for p_var: Variant in placements:
		var p: Dictionary = p_var as Dictionary
		var pid := str(p.get("id", ""))
		var url := str(p.get("url", ""))
		var light_data: Variant = p.get("light")
		# Pitch C Oakhaven: the woodland oaks and platypus are mounted by OakhavenDiorama.
		if pid.begins_with("prop:oak_") or pid == "landmark:old_outpost_oak" or pid == "growth:tier2_pond_totem":
			continue
		var fname := url.get_file()
		var target := _as_float(p.get("targetWidthTiles", 3.0), 3.0)
		var y_off := _as_float(p.get("yOffset", 0.0))
		var node: Node3D = null
		if url == "procedural://cold_forge_ruin":
			node = make_cold_forge_ruin(target)
		elif url == "procedural://village_cottage":
			node = make_village_cottage(target)
		elif url == "procedural://village_field":
			node = make_village_field(target)
		else:
			var path := "res://assets/models/" + fname
			if fname != "" and ResourceLoader.exists(path):
				var packed := town_scene(path)
				if packed != null:
					node = packed.instantiate() as Node3D
					var aabb := scene_aabb(node)
					var w := maxf(aabb.size.x, aabb.size.z)
					if w > 0.01:
						var s := target / w
						node.scale = Vector3.ONE * s
						y_off += -aabb.position.y * s # rest the model's base on y = 0
		if node == null:
			node = make_placeholder(str(p.get("id", fname)), target)
		var px := _as_float(p["x"])
		var pz := _as_float(p["z"])
		node.position = Vector3(px, y_off, pz)
		if p.has("rotationY"):
			node.rotation.y = _as_float(p["rotationY"])
		landmarks_root.add_child(node)
		if url != "procedural://village_field":
			add_ground_skirt(Vector3(px, 0.0, pz), target, node.rotation.y)
		if light_data is Dictionary:
			var ld: Dictionary = light_data as Dictionary
			var omni := OmniLight3D.new()
			var col := _as_int(ld.get("color", 0xffffff), 0xffffff)
			omni.light_color = Color(
				float((col >> 16) & 0xff) / 255.0,
				float((col >> 8) & 0xff) / 255.0,
				float(col & 0xff) / 255.0)
			omni.light_energy = _as_float(ld.get("intensity", 2.0), 2.0)
			omni.set_meta("base_energy", omni.light_energy)
			omni.omni_range = _as_float(ld.get("distance", 6.0), 6.0)
			omni.omni_attenuation = 1.2
			var off: Array = ld.get("offset", [0.0, 1.0, 0.0]) as Array
			# TS authored offsets in three.js handedness; Godot x runs the other way.
			var local := Vector3(-_as_float(off[0]), _as_float(off[1]), _as_float(off[2]))
			omni.position = node.position + local.rotated(Vector3.UP, node.rotation.y)
			landmarks_root.add_child(omni)
			if col == 0xff8c2b:
				forge_lights.append(omni)

	build_lot_markers()


## Oakhaven's .glb models (town lots, the oak, the platypus), kept loaded for
## the whole session. Without this they were freed on the way into a dungeon
## and parsed again on every walk back into town: ~80-100 ms on the main
## thread right as Oakhaven appeared. They are loaded at boot anyway (the game
## starts in Oakhaven), so holding them costs no extra load time.
var _town_scene_cache := {} # path -> PackedScene (or null when missing)


func town_scene(path: String) -> PackedScene:
	if not _town_scene_cache.has(path):
		_town_scene_cache[path] = load(path) as PackedScene if ResourceLoader.exists(path) else null
	return _town_scene_cache[path] as PackedScene


## Trodden-dirt Decal under a building so it sits *in* the ground instead
## of on it. Projects onto layer 1 only (terrain, grass, the building's own
## base); actors live on layer 2 and never pick up the stain.
func add_ground_skirt(at: Vector3, width: float, yaw: float) -> void:
	var d := Decal.new()
	d.texture_albedo = dirt_texture()
	var w := width * 0.95 + 1.4
	d.size = Vector3(w, 0.9, w)
	d.position = at + Vector3(0.0, 0.1, 0.0)
	d.rotation.y = yaw
	d.cull_mask = 1
	d.albedo_mix = 0.85
	d.upper_fade = 0.6
	d.lower_fade = 0.3
	landmarks_root.add_child(d)


var _dirt_tex: ImageTexture
func dirt_texture() -> ImageTexture:
	if _dirt_tex != null:
		return _dirt_tex
	const N := 128
	var noise := FastNoiseLite.new()
	noise.seed = 7
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var img := Image.create(N, N, false, Image.FORMAT_RGBA8)
	for y in N:
		for x in N:
			var u := (float(x) + 0.5) / N * 2.0 - 1.0
			var v := (float(y) + 0.5) / N * 2.0 - 1.0
			# Rounded-square falloff, edge broken up by noise.
			var r := pow(pow(absf(u), 4.0) + pow(absf(v), 4.0), 0.25)
			var n := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - smoothstep(0.55, 1.0, r + (n - 0.5) * 0.35)) * 1.0, 0.0, 1.0)
			var tone := lerpf(0.75, 1.15, n)
			var c := Color(0.42 * tone, 0.33 * tone, 0.23 * tone, a * 0.92)
			img.set_pixel(x, y, c)
	_dirt_tex = ImageTexture.create_from_image(img)
	return _dirt_tex


func _add_part_box(
	parent: Node3D,
	size: Vector3,
	pos: Vector3,
	color: Color,
	rot: Vector3 = Vector3.ZERO,
	emission: Color = Color.BLACK,
	metallic: float = 0.0,
	roughness: float = 0.85
) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.position = pos
	mi.rotation = rot
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.metallic = metallic
	mat.roughness = roughness
	if emission != Color.BLACK:
		mat.emission_enabled = true
		mat.emission = emission
		mat.emission_energy_multiplier = 1.6
	mi.material_override = mat
	parent.add_child(mi)
	return mi


func make_cold_forge_ruin(target: float) -> Node3D:
	var root := Node3D.new()
	var d := 2.6
	var stone := Color(0.37, 0.35, 0.38)
	var stone_dark := Color(0.26, 0.25, 0.28)
	var charred := Color(0.20, 0.14, 0.10)
	var iron := Color(0.24, 0.26, 0.29)
	# Weathered stone foundation plinth
	_add_part_box(root, Vector3(target, 0.14, d), Vector3(0.0, 0.07, 0.0), stone_dark)
	# Broken back & side stone walls
	_add_part_box(root, Vector3(target * 0.92, 0.65, 0.28), Vector3(0.0, 0.46, -d * 0.42), stone)
	_add_part_box(root, Vector3(0.28, 0.52, d * 0.72), Vector3(-target * 0.44, 0.40, -0.1), stone)
	_add_part_box(root, Vector3(0.28, 0.38, d * 0.52), Vector3(target * 0.44, 0.33, -0.28), stone)
	# Cold stone forge hearth + broken chimney stump (unlit ash inside)
	_add_part_box(root, Vector3(1.15, 0.85, 0.95), Vector3(-1.15, 0.56, -0.58), stone)
	_add_part_box(root, Vector3(0.70, 0.65, 0.70), Vector3(-1.15, 1.30, -0.62), stone_dark)
	_add_part_box(root, Vector3(0.60, 0.22, 0.35), Vector3(-1.15, 0.36, -0.18), Color(0.12, 0.12, 0.14))
	# Charred timber corner posts + fallen ridge beam
	_add_part_box(root, Vector3(0.18, 1.15, 0.18), Vector3(target * 0.38, 0.71, 0.88), charred)
	_add_part_box(root, Vector3(0.18, 0.92, 0.18), Vector3(-target * 0.38, 0.60, 0.88), charred)
	_add_part_box(root, Vector3(target * 0.55, 0.12, 0.14), Vector3(0.45, 0.48, 0.15), charred, Vector3(0.0, 0.22, -0.32))
	# Cold iron anvil on weathered oak block in front
	_add_part_box(root, Vector3(0.46, 0.34, 0.46), Vector3(0.65, 0.31, 0.55), Color(0.32, 0.22, 0.14))
	_add_part_box(root, Vector3(0.56, 0.24, 0.28), Vector3(0.65, 0.58, 0.55), iron, Vector3.ZERO, Color.BLACK, 0.65, 0.45)
	return root


func make_village_cottage(target: float) -> Node3D:
	var root := Node3D.new()
	var w := target * 0.84
	var d := target * 0.68
	var stone := Color(0.46, 0.43, 0.40)
	var plaster := Color(0.88, 0.81, 0.67)
	var timber := Color(0.28, 0.18, 0.11)
	var shingle := Color(0.56, 0.24, 0.16)
	var glow := Color(1.0, 0.74, 0.30)
	# Stone plinth >= 0.28 tall so meadow grass stays clear
	_add_part_box(root, Vector3(target, 0.28, d + 0.24), Vector3(0.0, 0.14, 0.0), stone)
	# Cream plaster cabin + corner timber posts
	_add_part_box(root, Vector3(w, 0.92, d), Vector3(0.0, 0.74, 0.0), plaster)
	for sx: float in [-w * 0.48, w * 0.48]:
		for sz: float in [-d * 0.48, d * 0.48]:
			_add_part_box(root, Vector3(0.14, 0.96, 0.14), Vector3(sx, 0.76, sz), timber)
	# Pitched gable roof + ridge beam + stone chimney
	var roof_w := target * 0.96
	var slope_d := d * 0.68
	_add_part_box(root, Vector3(roof_w, 0.11, slope_d), Vector3(0.0, 1.46, -d * 0.25), shingle, Vector3(0.58, 0.0, 0.0))
	_add_part_box(root, Vector3(roof_w, 0.11, slope_d), Vector3(0.0, 1.46, d * 0.25), shingle, Vector3(-0.58, 0.0, 0.0))
	_add_part_box(root, Vector3(roof_w + 0.08, 0.14, 0.16), Vector3(0.0, 1.74, 0.0), timber)
	_add_part_box(root, Vector3(0.32, 0.85, 0.32), Vector3(w * 0.28, 1.62, -d * 0.18), stone)
	# Front door + warm glowing window
	_add_part_box(root, Vector3(0.38, 0.68, 0.08), Vector3(-w * 0.20, 0.62, d * 0.51), timber)
	_add_part_box(root, Vector3(0.38, 0.34, 0.08), Vector3(w * 0.22, 0.76, d * 0.51), glow, Vector3.ZERO, Color(0.95, 0.65, 0.22))
	return root


func make_village_field(target: float) -> Node3D:
	var root := Node3D.new()
	var d := target * 0.82
	var timber := Color(0.36, 0.24, 0.14)
	var soil := Color(0.25, 0.17, 0.11)
	var ridge := Color(0.31, 0.22, 0.14)
	var crop_gold := Color(0.80, 0.72, 0.26)
	var crop_leaf := Color(0.36, 0.60, 0.24)
	# Timber raised bed frame + dark soil base
	_add_part_box(root, Vector3(target, 0.10, d), Vector3(0.0, 0.05, 0.0), soil)
	_add_part_box(root, Vector3(target, 0.16, 0.10), Vector3(0.0, 0.08, -d * 0.48), timber)
	_add_part_box(root, Vector3(target, 0.16, 0.10), Vector3(0.0, 0.08, d * 0.48), timber)
	_add_part_box(root, Vector3(0.10, 0.16, d), Vector3(-target * 0.48, 0.08, 0.0), timber)
	_add_part_box(root, Vector3(0.10, 0.16, d), Vector3(target * 0.48, 0.08, 0.0), timber)
	# Four tilled rows with alternating golden wheat and herb sprouts
	for r in 4:
		var rz := -d * 0.30 + float(r) * (d * 0.20)
		_add_part_box(root, Vector3(target * 0.80, 0.08, 0.16), Vector3(0.0, 0.12, rz), ridge)
		for c in 4:
			var cx := -target * 0.30 + float(c) * (target * 0.20)
			var col := crop_gold if (r + c) % 2 == 0 else crop_leaf
			_add_part_box(root, Vector3(0.14, 0.24, 0.14), Vector3(cx, 0.26, rz), col)
	return root


## Stakes on every open lot, straight from the core so the two can't disagree.
## Quiet until there is something to build: the name shows once Torin is ready,
## or while the forge stands elsewhere and could move.
func build_lot_markers() -> void:
	var board := UiKit.as_dict(state.get("townBoard"))
	var ready := UiKit.as_flag(board.get("canBuild"))
	var built := UiKit.as_flag(board.get("complete"))
	var stake_col := Color(0.72, 0.54, 0.24)
	var rim_col := Color(0.92, 0.72, 0.28) if ready else Color(0.46, 0.36, 0.22)
	for l_v: Variant in UiKit.as_list(board.get("lots")):
		var lot := UiKit.as_dict(l_v)
		if UiKit.as_flag(lot["current"]):
			continue
		var marker := Node3D.new()
		marker.position = Vector3(_as_float(lot["x"]), 0.0, _as_float(lot["z"]))
		var w := _as_float(lot["w"]) - 0.3
		var d := _as_float(lot["d"]) - 0.3
		var hx := w * 0.5
		var hz := d * 0.5
		for sx: float in [-hx, hx]:
			for sz: float in [-hz, hz]:
				_add_part_box(marker, Vector3(0.12, 0.52, 0.12), Vector3(sx, 0.26, sz), stake_col)
		for sz: float in [-hz, hz]:
			_add_part_box(marker, Vector3(w, 0.05, 0.06), Vector3(0.0, 0.34, sz), rim_col)
		for sx: float in [-hx, hx]:
			_add_part_box(marker, Vector3(0.06, 0.05, d), Vector3(sx, 0.34, 0.0), rim_col)
		var lbl := Label3D.new()
		var wish_star := "  ★" if UiKit.as_flag(lot["wish"]) and not UiKit.as_flag(board.get("wishClaimed")) else ""
		lbl.text = str(lot["label"]) + wish_star
		lbl.font_size = 42 if (ready or built) else 34
		lbl.pixel_size = 0.006
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.modulate = Color(1.0, 0.88, 0.52) if (ready or built) else Color(0.86, 0.80, 0.66, 0.85)
		lbl.outline_size = 8
		lbl.outline_modulate = Color(0.08, 0.07, 0.05)
		lbl.position = Vector3(0.0, 1.3, 0.0)
		marker.add_child(lbl)
		landmarks_root.add_child(marker)


func make_placeholder(label_text: String, target: float) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(target, 2.0, target)
	mi.mesh = box
	mi.position = Vector3(0.0, 1.0, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.45, 0.35)
	mi.material_override = mat
	root.add_child(mi)
	var label := Label3D.new()
	label.text = label_text
	label.font_size = 48
	label.pixel_size = 0.0065
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, 2.5, 0.0)
	root.add_child(label)
	return root


# Recursive AABB of a scene's meshes, in the scene root's local space.
var _aabb_acc := AABB()
var _aabb_first := true

func scene_aabb(root: Node3D) -> AABB:
	_aabb_first = true
	_aabb_acc = AABB()
	_collect_aabb(root, Transform3D.IDENTITY)
	return _aabb_acc

func _collect_aabb(n: Node, xf: Transform3D) -> void:
	var local := xf
	if n is Node3D:
		local = xf * (n as Node3D).transform
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			var ab := local * mi.get_aabb()
			if _aabb_first:
				_aabb_acc = ab
				_aabb_first = false
			else:
				_aabb_acc = _aabb_acc.merge(ab)
	for c in n.get_children():
		_collect_aabb(c, local)


# ---------------------------------------------------------------------------
# Entities: capsules + loot boxes, rebuilt per refresh, lerped per frame
# ---------------------------------------------------------------------------

## Actors persist across refreshes (keyed by entity id) so lunges, flashes
## and deaths can play on them. HP drops between snapshots become damage
## numbers, released by the matching fx cue. A zone change starts clean.
func refresh_entities() -> void:
	var zone: Dictionary = state["zone"]
	var pl: Dictionary = state["player"]
	var zid := str(zone["id"])
	if zid != entities_zone:
		entities_zone = zid
		clear_children(entities_root)
		entity_nodes.clear()
		entity_targets.clear()
		entity_hp.clear()
		dying.clear()
		cue_queue.clear()
	pending_numbers.clear()
	var seen := {}

	var p_x := _as_int(pl["x"])
	var p_y := _as_int(pl["y"])
	player_node = _sync_actor(seen, "player", Vector3(float(p_x), OakhavenDiorama.tile_elevation(zid, p_x, p_y), float(p_y)), _as_int(pl.get("hp", -1), -1),
		func() -> Node3D: return make_actor(RIM_PLAYER, 1.0, str(PLAYER_FIGURES.get(str(pl.get("starterClass", "")), "")), Color(0.30, 0.55, 1.00)))

	var comp_var: Variant = pl.get("companion")
	if comp_var is Dictionary:
		var comp: Dictionary = comp_var as Dictionary
		if _as_int(comp.get("hp", 0)) > 0 and _as_int(comp.get("respawnCooldown", 0)) == 0:
			var ckind := str(comp.get("kind", ""))
			var ccol := Color(0.45, 0.72, 1.00) if ckind in ["starlight_owl", "StarlightOwl"] else Color(0.22, 0.86, 0.78)
			var cname := str(comp.get("name", "Companion"))
			var cx := _as_int(comp["x"])
			var cy := _as_int(comp["y"])
			_sync_actor(seen, "companion", Vector3(float(cx), OakhavenDiorama.tile_elevation(zid, cx, cy), float(cy)), _as_int(comp.get("hp", -1), -1),
				func() -> Node3D:
					var cstem := str(COMPANION_FIGURES.get(ckind, ""))
					var cn := make_actor(RIM_COMPANION, 1.0, cstem, ccol)
					if figure_scene(cstem) == null:
						add_label(cn, cname) # a capsule needs its name; a figure doesn't
					return cn)

	for e_var: Variant in (zone.get("enemies", []) as Array):
		var e: Dictionary = e_var as Dictionary
		var boss := _as_bool(e.get("isBoss", false))
		var arch := str(e.get("archetype", ""))
		var ex := _as_int(e["x"])
		var ey := _as_int(e["y"])
		var e_pos := Vector3(float(ex), OakhavenDiorama.tile_elevation(zid, ex, ey), float(ey))
		var e_node := _sync_actor(seen, "enemy:" + str(e["id"]), e_pos, _as_int(e.get("hp", -1), -1),
			func() -> Node3D:
				var made := make_actor(RIM_BOSS if boss else RIM_ENEMY, 1.35 if boss else 1.0,
					str(ENEMY_FIGURES.get(arch, "")), Color(0.90, 0.25, 0.20), boss)
				add_health_bar(made)
				return made)
		_show_actor(e_node, _as_bool(e.get("visible", true), true), e_pos)
		_set_health_bar(
			e_node,
			_as_int(e.get("hp", 1), 1),
			_as_int(e.get("maxHp", 1), 1),
			_as_bool(e.get("alerted", false)),
			e.get("statuses", []) as Array
		)

	var npc_markers: Dictionary = state.get("npcMarkers", {}) as Dictionary
	for npc_var: Variant in (zone.get("npcs", []) as Array):
		var npc: Dictionary = npc_var as Dictionary
		var nid := str(npc["id"])
		var nname := str(npc["name"])
		var nx := _as_int(npc["x"])
		var ny := _as_int(npc["y"])
		var marker := str(npc_markers.get(nid, ""))
		var pstyle := _npc_plinth_style(nid, marker)
		var n_node := _sync_actor(seen, "npc:" + nid, Vector3(float(nx), OakhavenDiorama.tile_elevation(zid, nx, ny), float(ny)), -1,
			func() -> Node3D:
				var n := make_actor(RIM_NPC, 1.0, str(NPC_FIGURES.get(nid, "")), Color(0.30, 0.85, 0.40), false, pstyle)
				n.set_meta("npc_id", nid)
				n.set_meta("rest_yaw", _npc_rest_yaw(nid))
				n.set_meta("idle_phase", float(nid.hash() % 100) * 0.0628)
				var model_p := n.get_node_or_null("Body/Model") as Node3D
				if model_p != null:
					model_p.rotation.y = _npc_rest_yaw(nid)
				add_npc_labels(n, nid, nname)
				return n)
		_update_npc_badge_and_plinth(n_node, nid, nname, marker)
		_show_actor(n_node, _as_bool(npc.get("visible", true), true), n_node.position)

	for cr_var: Variant in (zone.get("critters", []) as Array):
		var cr: Dictionary = cr_var as Dictionary
		var crid := str(cr.get("id", "crit"))
		var crx := _as_int(cr.get("x", 0))
		var cry := _as_int(cr.get("y", 0))
		var cr_pos := Vector3(float(crx), OakhavenDiorama.tile_elevation(zid, crx, cry), float(cry))
		var cr_cat := str(cr.get("kind", "")).contains("cat")
		var cr_node := _sync_actor(seen, "critter:" + crid, cr_pos, -1,
			func() -> Node3D: return make_town_cat() if cr_cat else make_small_critter(str(cr.get("kind", ""))))
		_show_actor(cr_node, _as_bool(cr.get("visible", true), true), cr_pos)

	for l_var: Variant in (zone.get("loot", []) as Array):
		var l: Dictionary = l_var as Dictionary
		var lx := _as_int(l["x"])
		var ly := _as_int(l["y"])
		var l_pos := Vector3(float(lx), OakhavenDiorama.tile_elevation(zid, lx, ly), float(ly))
		var l_node := _sync_actor(seen, "loot:%d,%d" % [_as_int(l["x"]), _as_int(l["y"])], l_pos, -1,
			func() -> Node3D: return make_loot_box())
		_show_actor(l_node, _as_bool(l.get("visible", true), true), l_pos)
	for at_var: Variant in story_props:
		var at: Vector2i = at_var as Vector2i
		(story_props[at] as Node3D).visible = _sight_at(at.x, at.y) > 0

	# Gone from the snapshot: enemies (and a collapsing companion) wait for
	# their kill cue to pop; everything else just goes.
	for key_var: Variant in entity_nodes.keys():
		var key: String = str(key_var)
		if seen.has(key):
			continue
		var n: Node3D = entity_nodes[key] as Node3D
		var tgt: Vector3 = entity_targets.get(n, n.position) as Vector3
		entity_nodes.erase(key)
		entity_targets.erase(n)
		var last_hp := _as_int(entity_hp.get(key, 0))
		entity_hp.erase(key)
		if (key.begins_with("enemy:") or key == "companion") and is_instance_valid(n):
			var tk := _tile_key(tgt)
			if last_hp > 0:
				pending_numbers[tk] = _as_int(pending_numbers.get(tk, 0)) + last_hp
			dying[tk] = n
		elif is_instance_valid(n):
			n.queue_free()


## Out of sight is out of the picture. Coming into sight snaps to the tile, so
## nothing is seen sliding through a wall.
func _show_actor(n: Node3D, on: bool, at: Vector3) -> void:
	if on and not n.visible:
		n.position = at
	n.visible = on


func add_health_bar(actor: Node3D) -> void:
	var l := Label3D.new()
	l.name = "Health"
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.render_priority = 8
	l.pixel_size = 0.005
	l.font_size = 40
	l.outline_size = 10
	l.outline_modulate = Color(0.05, 0.03, 0.03, 0.9)
	l.position = Vector3(0.0, 1.75, 0.0)
	l.visible = false
	actor.add_child(l)


const STATUS_BADGE := {
	"stunned": "STUN",
	"poison": "PSN",
	"burn": "BRN",
	"bleed": "BLD",
	"chilled": "CHILL",
	"marked": "MARK",
	"shielded": "SHD",
}


## Shown once a foe is hurt, hunting you, or afflicted; quiet otherwise.
func _set_health_bar(actor: Node3D, hp: int, max_hp: int, alerted: bool, statuses: Array = []) -> void:
	var l := actor.get_node_or_null("Health") as Label3D
	if l == null:
		return
	var tags: PackedStringArray = []
	for st_v: Variant in statuses:
		if st_v is Dictionary:
			var k := str((st_v as Dictionary).get("kind", "")).to_lower()
			var b := str(STATUS_BADGE.get(k, ""))
			if b != "" and not (b in tags):
				tags.append(b)
	l.visible = alerted or hp < max_hp or not tags.is_empty()
	if l.visible:
		var bar := "%s %d" % [text_bar(hp, max_hp, 8), hp]
		l.text = (bar + "\n[" + " · ".join(tags) + "]") if not tags.is_empty() else bar
		l.modulate = Color(0.95, 0.32, 0.26).lerp(Color(0.55, 0.9, 0.45), clampf(float(hp) / float(maxi(1, max_hp)), 0.0, 1.0))


func _sync_actor(seen: Dictionary, key: String, target: Vector3, hp: int, make: Callable) -> Node3D:
	seen[key] = true
	var n: Node3D = entity_nodes.get(key) as Node3D
	if n == null or not is_instance_valid(n):
		n = make.call() as Node3D
		n.set_meta("ekey", key)
		_set_layer(n, 2) # ground decals skip actors
		entities_root.add_child(n)
		n.position = target
		entity_nodes[key] = n
	var old_target: Vector3 = entity_targets.get(n, target) as Vector3
	if old_target != target:
		face_actor(n, target - old_target)
	entity_targets[n] = target
	if hp >= 0:
		if entity_hp.has(key):
			var dmg := _as_int(entity_hp[key]) - hp
			if dmg > 0:
				var tk := _tile_key(target)
				pending_numbers[tk] = _as_int(pending_numbers.get(tk, 0)) + dmg
		entity_hp[key] = hp
	return n


func _tile_key(p: Vector3) -> String:
	return "%d,%d" % [roundi(p.x), roundi(p.z)]


## Live actor standing on (or walking to) a tile; loot never counts.
func actor_at(tx: int, ty: int) -> Node3D:
	var tk := "%d,%d" % [tx, ty]
	for key_var: Variant in entity_nodes:
		var key: String = str(key_var)
		if key.begins_with("loot:"):
			continue
		var n: Node3D = entity_nodes[key] as Node3D
		if _tile_key(entity_targets.get(n, n.position) as Vector3) == tk:
			return n
	return dying.get(tk) as Node3D


func _set_layer(n: Node, layer: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = 1 << (layer - 1)
	for c in n.get_children():
		_set_layer(c, layer)


# Tabletop miniatures: each actor is a figure on a walnut plinth with a
# faction-coloured rim. Figures live in assets/models/figures/<stem>.glb;
# an actor without one yet keeps the old capsule on the same plinth.
const FIGURE_DIR := "res://assets/models/figures/"
const PLAYER_FIGURES := {
	"Vanguard": "fig_vanguard",
	"Shadowcraft": "fig_shadowcraft",
	"Runecaster": "fig_runecaster",
	"Wanderer": "fig_wanderer",
}
const COMPANION_FIGURES := {
	"silverwind_lynx": "fig_lynx",
	"SilverwindLynx": "fig_lynx",
	"starlight_owl": "fig_owl",
	"StarlightOwl": "fig_owl",
}
const NPC_FIGURES := {"torin": "fig_npc_torin", "mira": "fig_npc_mira", "vance": "fig_npc_vance", "vex": "fig_npc_vex", "pell": "fig_npc_pell", "wren": "fig_npc_wren", "lyra": "fig_npc_lyra", "corvus": "fig_npc_corvus", "kaelen": "fig_npc_kaelen", "orin": "fig_npc_orin", "tomas": "fig_npc_tomas", "sylva": "fig_npc_sylva", "bram": "fig_npc_bram", "fenwick": "fig_npc_fenwick", "rowan": "fig_npc_rowan", "halda": "fig_npc_halda", "darek": "fig_npc_darek", "sella": "fig_npc_sella"}
const ENEMY_FIGURES := {"plague_rat": "fig_blight_rat", "crypt_skeleton": "fig_crypt_sentinel", "goblin_skirmisher": "fig_goblin", "bone_acolyte": "fig_bone_acolyte", "ash_cultist": "fig_ash_cultist", "grave_husk": "fig_grave_husk", "shadow_stalker": "fig_shadow_stalker", "blight_weaver": "fig_blight_weaver", "dread_wraith": "fig_dread_wraith", "rime_revenant": "fig_rime_revenant", "iron_golem": "fig_iron_golem", "cinder_wisp": "fig_cinder_wisp", "obsidian_warden": "fig_obsidian_warden", "spore_hulk": "fig_spore_hulk", "boss_bone_cantor": "fig_boss_bone_cantor", "boss_ashen_inquisitor": "fig_boss_ashen_inquisitor", "boss_malakor": "fig_boss_malakor"}
## Figure height in tiles (before the actor's scale factor).
const FIGURE_HEIGHT := {"fig_vanguard": 1.3, "fig_shadowcraft": 1.28, "fig_runecaster": 1.32, "fig_wanderer": 1.30, "fig_lynx": 0.85, "fig_owl": 0.95, "fig_npc_torin": 1.24, "fig_npc_mira": 1.26, "fig_npc_vance": 1.32, "fig_npc_vex": 1.28, "fig_npc_pell": 1.26, "fig_npc_wren": 1.26, "fig_npc_lyra": 1.26, "fig_npc_corvus": 1.30, "fig_npc_kaelen": 1.34, "fig_npc_orin": 1.26, "fig_npc_tomas": 1.18, "fig_npc_sylva": 1.30, "fig_npc_bram": 1.28, "fig_npc_fenwick": 1.24, "fig_npc_rowan": 1.32, "fig_npc_halda": 1.20, "fig_npc_darek": 1.34, "fig_npc_sella": 1.26, "fig_blight_rat": 0.78, "fig_crypt_sentinel": 1.4, "fig_goblin": 0.95, "fig_bone_acolyte": 1.35, "fig_ash_cultist": 1.35, "fig_grave_husk": 1.38, "fig_shadow_stalker": 1.35, "fig_blight_weaver": 1.38, "fig_dread_wraith": 1.35, "fig_rime_revenant": 1.40, "fig_iron_golem": 1.48, "fig_cinder_wisp": 1.32, "fig_obsidian_warden": 1.52, "fig_spore_hulk": 1.54, "fig_boss_bone_cantor": 1.38, "fig_boss_ashen_inquisitor": 1.42, "fig_boss_malakor": 1.48}
const PLINTH_H := 0.09
const RIM_PLAYER := Color(0.30, 0.55, 1.00)
const RIM_COMPANION := Color(0.22, 0.86, 0.78)
const RIM_ENEMY := Color(0.95, 0.22, 0.16)
const RIM_BOSS := Color(1.0, 0.72, 0.2)
const RIM_NPC := Color(0.40, 0.85, 0.45)
var _figure_cache := {} # stem -> PackedScene (or null when missing)


## Godot compiles a miniature's shader the first frame it is actually drawn
## (measured: ~330 ms on the dungeon step that revealed an enemy, and ~460 ms
## entering Cinderwatch while its figures loaded). Enemy and NPC meshes load
## on a background thread while the title is up, then each one is drawn for a
## single frame in a private viewport that matches the table's sun and shadows.
## The main camera never sees it. Town figures already on screen are cache hits.
func _warm_enemy_figures() -> void:
	var seen := {}
	var stems: Array[String] = []
	var paths: Array[String] = []
	for table: Variant in [ENEMY_FIGURES, NPC_FIGURES]:
		for stem: Variant in (table as Dictionary).values():
			var s := str(stem)
			if s == "" or seen.has(s):
				continue
			seen[s] = true
			stems.append(s)
			var path := FIGURE_DIR + s + ".glb"
			if _figure_cache.has(s) or not ResourceLoader.exists(path):
				paths.append("")
			elif ResourceLoader.load_threaded_request(path) == OK:
				paths.append(path)
			else:
				paths.append("")
	var vp := SubViewport.new()
	vp.name = "FigureWarmup"
	vp.own_world_3d = true
	vp.size = Vector2i(64, 64)
	vp.transparent_bg = true
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env_node := WorldEnvironment.new()
	var src := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if src != null and src.environment != null:
		var env := src.environment.duplicate(true) as Environment
		# Fog stays, so the miniature shader matches the table. SSAO, SSIL and
		# glow are full-screen passes; a second copy of them hitch the title.
		env.ssao_enabled = false
		env.ssil_enabled = false
		env.glow_enabled = false
		env.adjustment_enabled = false
		env_node.environment = env
	var light := DirectionalLight3D.new()
	light.shadow_enabled = true
	light.shadow_blur = sun.shadow_blur
	light.directional_shadow_mode = sun.directional_shadow_mode
	light.directional_shadow_max_distance = 16.0
	light.rotation_degrees = sun.rotation_degrees
	light.light_color = sun.light_color
	light.light_energy = sun.light_energy
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 50.0
	cam.position = Vector3(0.0, 1.1, 2.6)
	var holder := Node3D.new()
	holder.name = "Holder"
	vp.add_child(env_node)
	vp.add_child(light)
	vp.add_child(cam)
	vp.add_child(holder)
	add_child(vp)
	# Combat sparks compile here too, so the first swing does not pay for them.
	for scene: Variant in [VFX_HIT, VFX_SLASH, VFX_SPARKLE]:
		holder.add_child((scene as PackedScene).instantiate())
	await get_tree().process_frame
	for child: Variant in holder.get_children():
		(child as Node).queue_free()
	for i: int in stems.size():
		var stem := stems[i]
		var path := paths[i]
		var scene := _figure_cache.get(stem) as PackedScene
		if scene == null and path != "":
			var spins := 0
			while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and spins < 180:
				await get_tree().process_frame
				spins += 1
			if ResourceLoader.load_threaded_get_status(path) != ResourceLoader.THREAD_LOAD_LOADED:
				continue
			scene = ResourceLoader.load_threaded_get(path) as PackedScene
			_figure_cache[stem] = scene
		if scene == null:
			continue
		var n := scene.instantiate() as Node3D
		if n == null:
			continue
		holder.add_child(n)
		await get_tree().process_frame
		n.queue_free()
	if is_instance_valid(vp):
		vp.queue_free()


## The first stair down used to pay for the lit-dungeon look all at once:
## volumetric fog, the mist FogVolume, the dust particles, the torch post
## materials, the stone textures and the dual-paraboloid torch shadow
## (frame hitches up to ~290 ms, audit 2026-12-03 #3). A tiny lit room with
## the real DungeonLook and DungeonShape code is drawn for a few frames in a
## private viewport while the title is up, then freed. The main camera never
## sees it.
func _warm_dungeon_look() -> void:
	var zid := "dungeon_1"
	# The sculpted props were loaded on the first floor's terrain build, on
	# the main thread. Load them in the background now.
	var prop_kinds: Array[String] = []
	for kind: Variant in PROP_MODELS:
		var path := PROP_DIR + str((PROP_MODELS[kind] as Array)[0]) + ".glb"
		if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
			prop_kinds.append(str(kind))
	var vp := SubViewport.new()
	vp.name = "DungeonWarmup"
	vp.own_world_3d = true
	vp.size = Vector2i(64, 64)
	vp.handle_input_locally = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env_node := WorldEnvironment.new()
	var env: Environment = null
	var src := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if src != null and src.environment != null:
		env = src.environment.duplicate(true) as Environment
		env.ssao_enabled = false # full-screen passes, already compiled by the title
		env.ssil_enabled = false
		env.glow_enabled = false
		env_node.environment = env
	var holder := Node3D.new()
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-60.0, 30.0, 0.0)
	var torch := OmniLight3D.new()
	torch.position = Vector3(2.0, 1.9, 2.0)
	var cam := Camera3D.new()
	cam.current = true
	cam.fov = 60.0
	cam.position = Vector3(2.0, 7.0, 6.5)
	cam.rotation_degrees = Vector3(-55.0, 0.0, 0.0)
	vp.add_child(env_node)
	vp.add_child(light)
	vp.add_child(torch)
	vp.add_child(cam)
	vp.add_child(holder)
	add_child(vp)
	var look := DungeonLook.new()
	look.setup(holder)
	if env != null:
		look.apply_env(zid, env, light, torch)
	var tiles: Array = [
		["wall", "wall", "wall", "wall", "wall"],
		["wall", "floor", "floor", "torch", "wall"],
		["wall", "floor", "floor", "floor", "wall"],
		["wall", "wall", "floor", "wall", "wall"],
		["wall", "floor", "floor", "floor", "wall"],
	]
	look.build(tiles, zid)
	for t: Variant in look.torches:
		((t as Array)[1] as Node3D).visible = true
	# make_multimesh records its materials for the live terrain; keep those.
	var keep_cut := cutaway_mat
	var keep_fog := fog_mats.size()
	var shape := DungeonShape.pieces(tiles, TALL_HEIGHTS, DungeonLook.wall_color(zid), DungeonLook.theme_for(zid), DungeonLook.look(zid)["flame"] as Color)
	var flat: Array = []
	var tall: Array = []
	for y: int in tiles.size():
		for x: int in (tiles[y] as Array).size():
			var k := str((tiles[y] as Array)[x])
			(tall if TALL_HEIGHTS.has(k) else flat).append({"x": x, "y": y, "kind": k, "used": false})
	for mmi: MultiMeshInstance3D in [make_multimesh(flat, false, false, zid, shape), make_multimesh(tall, true, false, zid, shape)]:
		if mmi != null:
			holder.add_child(mmi)
	cutaway_mat = keep_cut
	fog_mats.resize(keep_fog)
	for i: int in 4:
		await get_tree().process_frame
	# Each prop drawn once under the torch, so its materials compile here.
	for kind: String in prop_kinds:
		var path := PROP_DIR + str((PROP_MODELS[kind] as Array)[0]) + ".glb"
		var spins := 0
		while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS and spins < 300:
			await get_tree().process_frame
			spins += 1
		if not is_instance_valid(vp):
			return
		var model := make_prop_model(kind, false)
		if model == null:
			continue
		model.position = Vector3(2.0, 0.0, 2.0)
		holder.add_child(model)
		await get_tree().process_frame
		model.queue_free()
	if is_instance_valid(vp):
		vp.queue_free()


func figure_scene(stem: String) -> PackedScene:
	if stem == "":
		return null
	if not _figure_cache.has(stem):
		var path := FIGURE_DIR + stem + ".glb"
		if not ResourceLoader.exists(path):
			_figure_cache[stem] = null
		elif ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_figure_cache[stem] = ResourceLoader.load_threaded_get(path)
		else:
			# load() joins the title warmup when that request is still running.
			_figure_cache[stem] = load(path)
	return _figure_cache[stem] as PackedScene


## Root (lerped to the tile) -> "Body" pivot (juice transforms) ->
## plinth + "Model" pivot (facing yaw) -> figure or capsule.
func make_actor(rim: Color, scale_factor: float, stem := "", capsule_color := Color.WHITE, is_boss := false, plinth_style := "combat") -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)

	# Grounded contact shadow disc under every miniature plinth.
	var shadow_disc := MeshInstance3D.new()
	var disc_r := 0.50 if is_boss else 0.42
	shadow_disc.mesh = _shared_cylinder(disc_r, disc_r, 0.01, 20)
	shadow_disc.position.y = 0.006
	shadow_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shadow_disc.material_override = _shared_shadow_mat()
	body.add_child(shadow_disc)

	var plinth_h := PLINTH_H * 1.25 if is_boss else PLINTH_H
	var plinth_segs := 28 if is_boss else 24
	var top_rad := 0.40 if is_boss else 0.34
	var bot_rad := 0.45 if is_boss else 0.38
	var plinth_col := Color(0.14, 0.10, 0.08) if is_boss else Color(0.20, 0.13, 0.08)
	var ring_col := Color(0.95, 0.74, 0.22) if is_boss else rim
	var ring_emit := 0.65 if is_boss else 0.50
	var ring_metal := 0.85 if is_boss else 0.0

	match plinth_style:
		"npc_quest":
			plinth_h = 0.065
			plinth_segs = 8 # octagonal carved stone & brass
			top_rad = 0.35
			bot_rad = 0.39
			plinth_col = Color(0.28, 0.26, 0.24)
			ring_col = Color(1.0, 0.82, 0.30)
			ring_emit = 0.45
			ring_metal = 0.65
		"npc_merchant":
			plinth_h = 0.055
			plinth_segs = 16 # beveled warm timber
			top_rad = 0.34
			bot_rad = 0.37
			plinth_col = Color(0.27, 0.17, 0.09)
			ring_col = Color(0.92, 0.56, 0.24)
			ring_emit = 0.32
		"npc_folk":
			plinth_h = 0.038
			plinth_segs = 24 # ultra-low mossy stone disc
			top_rad = 0.32
			bot_rad = 0.34
			plinth_col = Color(0.24, 0.26, 0.22)
			ring_col = Color(0.48, 0.62, 0.50)
			ring_emit = 0.14

	var plinth := MeshInstance3D.new()
	plinth.mesh = _shared_cylinder(top_rad, bot_rad, plinth_h, plinth_segs)
	plinth.position.y = plinth_h * 0.5
	plinth.material_override = _shared_plinth_mat(plinth_col, 0.45 if is_boss else 0.58)
	body.add_child(plinth)

	var ring := MeshInstance3D.new()
	ring.name = "PlinthRing"
	var rc := CylinderMesh.new()
	rc.top_radius = bot_rad + 0.015
	rc.bottom_radius = bot_rad + 0.020
	rc.height = 0.045 if is_boss else 0.028
	rc.radial_segments = plinth_segs
	ring.mesh = rc
	ring.position.y = rc.height * 0.5
	var rm := StandardMaterial3D.new()
	rm.albedo_color = ring_col
	rm.metallic = ring_metal
	rm.roughness = 0.28 if is_boss else 0.5
	rm.emission_enabled = true
	rm.emission = ring_col
	rm.emission_energy_multiplier = ring_emit
	ring.material_override = rm
	body.add_child(ring)

	if is_boss:
		var top_ring := MeshInstance3D.new()
		var trc := CylinderMesh.new()
		trc.top_radius = 0.415
		trc.bottom_radius = 0.422
		trc.height = 0.018
		trc.radial_segments = 28
		top_ring.mesh = trc
		top_ring.position.y = plinth_h - 0.013
		top_ring.material_override = rm
		body.add_child(top_ring)

	var model := Node3D.new()
	model.name = "Model"
	model.position.y = plinth_h
	body.add_child(model)
	var packed := figure_scene(stem)
	if packed != null:
		var fig: Node3D = packed.instantiate() as Node3D
		if not _aabb_cache.has(stem):
			_aabb_cache[stem] = scene_aabb(fig)
		var aabb: AABB = _aabb_cache[stem]
		if aabb.size.y > 0.001:
			var s := _as_float(FIGURE_HEIGHT.get(stem, 1.0), 1.0) / aabb.size.y
			fig.scale = Vector3.ONE * s
			var c := aabb.get_center()
			fig.position = Vector3(-c.x * s, -aabb.position.y * s, -c.z * s)
		model.add_child(fig)
	else:
		var mi := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.26
		cap.height = 0.95
		mi.mesh = cap
		mi.position.y = 0.475
		var mat := StandardMaterial3D.new()
		mat.albedo_color = capsule_color
		mat.roughness = 0.7
		mi.material_override = mat
		model.add_child(mi)

	# Hit-flash: an additive overlay on the figure (not the plinth); juice
	# tweens its alpha.
	var flash := StandardMaterial3D.new()
	flash.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	flash.albedo_color = Color(1, 1, 1, 0)
	_set_overlay(model, flash)
	root.set_meta("flash", flash)
	root.scale = Vector3.ONE * scale_factor
	return root


func _shared_cylinder(top: float, bottom: float, height: float, segments: int) -> CylinderMesh:
	var key := "cyl %s %s %s %d" % [top, bottom, height, segments]
	if not _shared_res.has(key):
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = height
		m.radial_segments = segments
		_shared_res[key] = m
	return _shared_res[key] as CylinderMesh


func _shared_shadow_mat() -> StandardMaterial3D:
	if not _shared_res.has("shadow"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.03, 0.03, 0.04, 0.46)
		_shared_res["shadow"] = m
	return _shared_res["shadow"] as StandardMaterial3D


func _shared_plinth_mat(color: Color, roughness: float) -> StandardMaterial3D:
	var key := "plinth %s %s" % [color, roughness]
	if not _shared_res.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = roughness
		_shared_res[key] = m
	return _shared_res[key] as StandardMaterial3D


func _set_overlay(n: Node, mat: Material) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).material_overlay = mat
	for c in n.get_children():
		_set_overlay(c, mat)


## Turn a figure to face a world direction (x, z); figures face +Z at rest.
func face_actor(n: Node3D, dir: Vector3) -> void:
	if n == null or dir.length() < 0.01:
		return
	var model := n.get_node_or_null("Body/Model") as Node3D
	if model != null:
		model.rotation.y = atan2(dir.x, dir.z)


func make_loot_box() -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.45, 0.30, 0.45)
	mi.mesh = box
	mi.position = Vector3(0.0, 0.15, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.75, 0.25)
	mat.metallic = 0.4
	mat.roughness = 0.35
	mi.material_override = mat
	root.add_child(mi)
	return root


func add_label(parent: Node3D, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.0065
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.modulate = Color(0.95, 0.97, 1.0)
	label.outline_size = 8
	label.outline_modulate = Color(0.05, 0.05, 0.08)
	label.position = Vector3(0.0, 1.6, 0.0)
	parent.add_child(label)


func _npc_plinth_style(nid: String, marker: String) -> String:
	if marker == "turnin" or marker == "offer" or nid == "vance":
		return "npc_quest"
	if nid in ["torin", "mira", "vex", "bram", "halda", "orin"]:
		return "npc_merchant"
	return "npc_folk"


func _npc_rest_yaw(nid: String) -> float:
	match nid:
		"torin":
			return 0.25
		"mira":
			return -0.35
		"vance":
			return -2.75 # watches the breach behind him / player ahead
		"vex":
			return 1.35 # leans east out of the SW alley
		"pell":
			return -0.60
		"wren":
			return 1.45 # faces Candle Shrine
		_:
			return 0.0


func _npc_role_tag(nid: String) -> String:
	match nid:
		"torin":
			return "⚒ Forge"
		"mira":
			return "✦ Potions & Rest"
		"vex":
			return "◈ Broker"
		"vance":
			return "Watch Captain"
		_:
			return ""


func add_npc_labels(parent: Node3D, nid: String, nname: String) -> void:
	var name_lbl := Label3D.new()
	name_lbl.name = "NpcNameLabel"
	var role := _npc_role_tag(nid)
	name_lbl.text = nname if role == "" else "%s\n%s" % [nname, role]
	name_lbl.font_size = 40 if role != "" else 34
	name_lbl.pixel_size = 0.006
	name_lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	name_lbl.modulate = Color(0.98, 0.96, 0.88) if role != "" else Color(0.84, 0.86, 0.82)
	name_lbl.outline_size = 8
	name_lbl.outline_modulate = Color(0.05, 0.05, 0.08)
	name_lbl.position = Vector3(0.0, 1.62, 0.0)
	parent.add_child(name_lbl)

	var badge := Label3D.new()
	badge.name = "NpcBadgeLabel"
	badge.text = ""
	badge.font_size = 68
	badge.pixel_size = 0.0075
	badge.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	badge.modulate = Color(1.0, 0.90, 0.30)
	badge.outline_size = 10
	badge.outline_modulate = Color(0.08, 0.05, 0.02)
	badge.position = Vector3(0.0, 2.30, 0.0)
	badge.visible = false
	parent.add_child(badge)


func _update_npc_badge_and_plinth(n: Node3D, _nid: String, _nname: String, marker: String) -> void:
	if n == null:
		return
	var badge := n.get_node_or_null("NpcBadgeLabel") as Label3D
	if badge != null:
		if marker == "turnin":
			badge.text = "?"
			badge.modulate = Color(1.0, 0.92, 0.35)
			badge.visible = true
		elif marker == "offer":
			badge.text = "!"
			badge.modulate = Color(1.0, 0.86, 0.25)
			badge.visible = true
		else:
			badge.visible = false


## Wild critters: a small rounded body tinted by kind. Only towns have the cat.
func make_small_critter(kind: String) -> Node3D:
	var root := Node3D.new()
	var mi := MeshInstance3D.new()
	var body := SphereMesh.new()
	body.radius = 0.13
	body.height = 0.2
	body.radial_segments = 12
	body.rings = 6
	mi.mesh = body
	mi.position.y = 0.1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.from_hsv(float(kind.hash() % 60) / 360.0 + 0.05, 0.35, 0.5)
	mat.roughness = 0.9
	mi.material_override = mat
	root.add_child(mi)
	return root


func make_town_cat() -> Node3D:
	var root := Node3D.new()
	var fur := Color(0.86, 0.56, 0.24)
	var cream := Color(0.96, 0.88, 0.74)
	var body := MeshInstance3D.new()
	var bmesh := BoxMesh.new()
	bmesh.size = Vector3(0.24, 0.20, 0.32)
	body.mesh = bmesh
	body.position = Vector3(0.0, 0.10, 0.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = fur
	body.material_override = mat
	root.add_child(body)
	var head := MeshInstance3D.new()
	var hmesh := BoxMesh.new()
	hmesh.size = Vector3(0.18, 0.16, 0.18)
	head.mesh = hmesh
	head.position = Vector3(0.0, 0.24, 0.10)
	head.material_override = mat
	root.add_child(head)
	var chest := MeshInstance3D.new()
	var cmesh := BoxMesh.new()
	cmesh.size = Vector3(0.14, 0.12, 0.06)
	chest.mesh = cmesh
	chest.position = Vector3(0.0, 0.12, 0.16)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = cream
	chest.material_override = cmat
	root.add_child(chest)
	for sx: float in [-0.06, 0.06]:
		var ear := MeshInstance3D.new()
		var emesh := BoxMesh.new()
		emesh.size = Vector3(0.05, 0.07, 0.04)
		ear.mesh = emesh
		ear.position = Vector3(sx, 0.34, 0.12)
		ear.material_override = mat
		root.add_child(ear)
	return root


# ---------------------------------------------------------------------------
# Camera, input, per-frame updates
# ---------------------------------------------------------------------------

func _process(delta: float) -> void:
	# Smooth entity movement toward their tile positions.
	var w := minf(1.0, delta * 10.0)
	for node_var: Variant in entity_targets.keys():
		var node: Node3D = node_var as Node3D
		if is_instance_valid(node):
			var tgt: Vector3 = entity_targets[node] as Vector3
			node.position = node.position.lerp(tgt, w)
	fog.tick(delta)
	_drain_cues(delta)
	_animate_town_npcs(delta)
	update_camera(delta)
	update_held_movement(delta)
	_step_auto(delta)
	_sync_chrome()
	_update_look()


func _animate_town_npcs(delta: float) -> void:
	var t := float(Time.get_ticks_msec()) * 0.001
	for key_var: Variant in entity_nodes.keys():
		var key := str(key_var)
		if not key.begins_with("npc:"):
			continue
		var n := entity_nodes[key] as Node3D
		if n == null or not is_instance_valid(n):
			continue
		var phase := _as_float(n.get_meta("idle_phase", 0.0))
		var body := n.get_node_or_null("Body") as Node3D
		if body != null:
			body.scale.y = 1.0 + sin(t * 2.1 + phase) * 0.016
		var model := n.get_node_or_null("Body/Model") as Node3D
		if model != null:
			var goal_yaw := _as_float(n.get_meta("rest_yaw", 0.0)) + sin(t * 1.15 + phase) * 0.06
			if player_node != null and n.position.distance_to(player_node.position) <= 3.0:
				var to_p := player_node.position - n.position
				if to_p.length() > 0.1:
					goal_yaw = atan2(to_p.x, to_p.z)
			model.rotation.y = lerp_angle(model.rotation.y, goal_yaw, minf(1.0, delta * 5.0))


func update_camera(delta: float) -> void:
	_flicker_forge(delta)
	if player_node == null:
		return
	var target := player_node.position # entities_root sits at the origin
	if player_torch != null and player_torch.visible and dungeon_look.active:
		dungeon_look.tick(delta, target, Vector3(0.0, 0.0, 1.0).rotated(Vector3.UP, cam_yaw), player_torch)
	elif player_torch != null and player_torch.visible:
		player_torch.position = target + Vector3(0.0, 1.85, 0.0)
		player_torch.light_energy = 2.3 + sin(Time.get_ticks_msec() * 0.008) * 0.16
	if not camera_snapped:
		camera_rig.position = target
		camera_snapped = true
	else:
		camera_rig.position = camera_rig.position.lerp(target, minf(1.0, delta * 6.0))
	var offset := cam_offset()
	camera.position = offset.rotated(Vector3.UP, cam_yaw)
	var shake: Vector2 = juice.shake_offset(delta)
	camera.h_offset = shake.x
	camera.v_offset = shake.y
	var look := camera_rig.position + Vector3(0.0, 0.8, 0.0)
	if camera.global_position.distance_squared_to(look) > 0.01:
		camera.look_at(look, Vector3.UP)
	if cutaway_mat != null:
		cutaway_mat.set_shader_parameter("player_pos", player_node.position)
		cutaway_mat.set_shader_parameter("cam_pos", camera.global_position)
		# Chase view sits low behind the player, so it needs a wider cut.
		cutaway_mat.set_shader_parameter("cut_radius", 2.4 if chase_mode else 1.8)


## Camera offset from the player. Overhead is a ~45-degree diorama tilt
## (close enough that actors read as figures, far enough to see a room).
func cam_offset() -> Vector3:
	if chase_mode:
		return Vector3(0.0, 7.0, 9.0)
	return Vector3(0.0, 13.5, 12.0) * cam_zoom


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_look_armed = true
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and title_screen == null:
		var mb := event as InputEventMouseButton
		if modal_open():
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			cam_zoom = clampf(cam_zoom - 0.08, CAM_ZOOM_MIN, CAM_ZOOM_MAX)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			cam_zoom = clampf(cam_zoom + 0.08, CAM_ZOOM_MIN, CAM_ZOOM_MAX)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_click_world(mb.position)
		return
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		_pad_input(event)
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if not k.pressed or k.echo:
			return
		if title_screen != null:
			return # Continue / New Game first
		flush_cues() # never make the player wait on an animation
		if auto_kind != "":
			auto_kind = "" # any key stops walking on its own
			if k.physical_keycode == KEY_X or k.physical_keycode == KEY_ESCAPE:
				return
		if k.physical_keycode == KEY_ESCAPE:
			_back()
			return
		if screen_open():
			_screen_key(k.physical_keycode)
			return
		if death_panel != null and death_panel.visible:
			if k.physical_keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				death_panel.hide()
				_sync_chrome()
			return
		if dialogue_panel.visible:
			if k.physical_keycode >= KEY_1 and k.physical_keycode <= KEY_9:
				var idx := int(k.physical_keycode - KEY_1)
				if idx >= 0 and idx < _dialogue_choice_ids.size():
					if prompt_open:
						_on_prompt_choice(_dialogue_choice_ids[idx])
					else:
						_on_dialogue_choice(_dialogue_choice_ids[idx])
			return
		if k.physical_keycode == KEY_K and not (merchant_panel.visible or dialogue_panel.visible):
			toggle_skills_panel()
			return
		if merchant_panel.visible or dialogue_panel.visible or skills_panel.visible:
			return # modal is up; don't act or move camera behind it
		match k.physical_keycode:
			KEY_V:
				chase_mode = not chase_mode
			KEY_MINUS:
				cam_zoom = clampf(cam_zoom + 0.12, CAM_ZOOM_MIN, CAM_ZOOM_MAX)
			KEY_EQUAL:
				cam_zoom = clampf(cam_zoom - 0.12, CAM_ZOOM_MIN, CAM_ZOOM_MAX)
			KEY_BRACKETLEFT:
				cam_yaw += PI * 0.5
			KEY_BRACKETRIGHT:
				cam_yaw -= PI * 0.5
			KEY_F, KEY_ENTER, KEY_KP_ENTER:
				_act_or_confirm()
			_:
				var code := k.physical_keycode
				if _shortcut(code):
					return
				if code >= KEY_1 and code <= KEY_5:
					var slot := int(code - KEY_1)
					do_session_action(func() -> String: return session.trigger_hotbar(slot))
					return
				if code == KEY_TAB:
					session.cycle_target()
					refresh()
					return
				if code == KEY_SPACE or code == KEY_PERIOD:
					do_session_action(func() -> String: return session.wait_turn())
					return
				var d := key_dir(code)
				if d != Vector2i.ZERO:
					if is_aiming():
						var w := screen_dir_to_world(d)
						session.move_aim(w.x, w.y)
						refresh()
					else:
						do_move(d)
						move_timer = MOVE_REPEAT


func screen_open() -> bool:
	return pack_screen.visible or journal_screen.visible or town_screen.visible or pause_menu.visible or ending_screen.visible


func modal_open() -> bool:
	return title_screen != null or screen_open() or merchant_panel.visible or dialogue_panel.visible or skills_panel.visible or (death_panel != null and death_panel.visible)


func _act_or_confirm() -> void:
	if is_aiming():
		do_session_action(func() -> String: return session.confirm_target())
	elif not modal_open():
		do_interact()


## One "back" for Esc and the pad's B: close the top thing, else pause.
func _back() -> void:
	if death_panel != null and death_panel.visible:
		death_panel.hide()
		_sync_chrome()
	elif pack_screen.visible:
		pack_screen.hide()
	elif journal_screen.visible:
		journal_screen.hide()
	elif town_screen.visible:
		town_screen.hide()
	elif ending_screen.visible:
		ending_screen.hide()
	elif pause_menu.visible:
		GameSettings.save()
		pause_menu.hide()
	elif is_aiming():
		session.cancel_aim()
		refresh()
	elif skills_panel.visible:
		skills_panel.hide()
	elif merchant_panel.visible:
		merchant_panel.hide()
	elif dialogue_panel.visible:
		_on_dialogue_close()
	else:
		_open_pause()


func _screen_key(code: Key) -> void:
	if code == KEY_I and pack_screen.visible:
		pack_screen.hide()
	elif code == KEY_J and journal_screen.visible:
		journal_screen.hide()
	elif code == KEY_T and town_screen.visible:
		town_screen.hide()


func _shortcut(code: Key) -> bool:
	match code:
		KEY_I:
			pack_screen.open()
		KEY_J:
			journal_screen.open()
		KEY_T:
			town_screen.open(UiKit.as_dict(state.get("townBoard")))
		KEY_H:
			_pack_result(UiKit.parse(session.pack_action("quick_heal", "")))
		KEY_R:
			_pack_result(UiKit.parse(session.pack_action("rest", "")))
		KEY_X:
			auto_kind = "explore"
		KEY_M:
			minimap_enabled = not minimap_enabled
			_sync_chrome()
		_:
			return false
	return true


func _open_pause() -> void:
	var f: Dictionary = state.get("player", {}) as Dictionary
	pause_menu.open(not f.is_empty() and _as_bool(state.get("storyFinished", false)))


## Say why a pack action failed; otherwise show what changed.
func _pack_result(r: Dictionary) -> void:
	if not UiKit.as_flag(r.get("ok")):
		toast(str(r.get("msg", "")))
		return
	handle_event(str(r.get("event", "none")))
	refresh()


var _toast: Label
var _toast_tween: Tween

func toast(text: String) -> void:
	if text == "":
		return
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.6)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)


## Walk to a clicked tile (or strike / step if it is next to you).
func _click_world(at: Vector2) -> void:
	var from := camera.project_ray_origin(at)
	var dir := camera.project_ray_normal(at)
	if absf(dir.y) < 0.001:
		return
	var zone: Dictionary = state["zone"]
	var map_w := 0
	var map_h := 0
	if zone.has("tiles"):
		var tiles: Array = zone["tiles"] as Array
		map_h = tiles.size()
		if map_h > 0 and tiles[0] is Array:
			map_w = (tiles[0] as Array).size()
	var goal := OakhavenDiorama.click_tile(str(zone["id"]), map_w, map_h, from, dir)
	var pl: Dictionary = state["player"]
	var d := goal - Vector2i(_as_int(pl["x"]), _as_int(pl["y"]))
	flush_cues()
	if is_aiming():
		var aim: Variant = state.get("aimedTarget")
		var cur := Vector2i(_as_int(pl["x"]), _as_int(pl["y"]))
		if aim is Dictionary:
			cur = Vector2i(_as_int((aim as Dictionary)["x"]), _as_int((aim as Dictionary)["y"]))
		if goal == cur:
			_act_or_confirm()
		else:
			session.move_aim(goal.x - cur.x, goal.y - cur.y)
			refresh()
		return
	if d == Vector2i.ZERO:
		do_interact()
	elif maxi(absi(d.x), absi(d.y)) == 1:
		var before: Dictionary = pl
		handle_event(session.move_player(d.x, d.y))
		refresh()
		var after: Dictionary = state["player"]
		if before["x"] != after["x"] or before["y"] != after["y"]:
			play_step()
		elif actor_at(goal.x, goal.y) != null:
			do_interact() # an NPC in the way: talk to them
	else:
		auto_goal = goal
		auto_kind = "travel"


func _step_auto(_delta: float) -> void:
	if auto_kind == "" or move_timer > 0.0:
		return
	if modal_open() or is_aiming():
		auto_kind = ""
		return
	move_timer = MOVE_REPEAT * 0.7
	flush_cues()
	var explore := auto_kind == "explore"
	var r := UiKit.parse(session.auto_explore_step() if explore else session.travel_step(auto_goal.x, auto_goal.y))
	if not UiKit.as_flag(r.get("ok")):
		auto_kind = ""
		if str(r.get("msg")) != "Arrived.":
			toast(str(r.get("msg", "")))
		return
	var keep := auto_kind
	handle_event(str(r.get("event", "none")))
	if auto_kind != "":
		auto_kind = keep
	refresh()
	play_step()


func _pad_input(event: InputEvent) -> void:
	if title_screen != null:
		return
	var jm := event as InputEventJoypadMotion
	if jm != null:
		if jm.axis == JOY_AXIS_LEFT_X:
			pad_move.x = signi(int(jm.axis_value * 1.8))
		elif jm.axis == JOY_AXIS_LEFT_Y:
			pad_move.y = -signi(int(jm.axis_value * 1.8))
		return
	var jb := event as InputEventJoypadButton
	match jb.button_index:
		JOY_BUTTON_DPAD_LEFT:
			pad_move.x = -1 if jb.pressed else 0
		JOY_BUTTON_DPAD_RIGHT:
			pad_move.x = 1 if jb.pressed else 0
		JOY_BUTTON_DPAD_UP:
			pad_move.y = 1 if jb.pressed else 0
		JOY_BUTTON_DPAD_DOWN:
			pad_move.y = -1 if jb.pressed else 0
	if not jb.pressed:
		return
	flush_cues()
	auto_kind = ""
	if jb.button_index == JOY_BUTTON_B:
		_back()
		return
	if jb.button_index == JOY_BUTTON_START:
		if modal_open():
			_back()
		else:
			_open_pause()
		return
	if modal_open():
		return # the focused button takes A / D-pad by itself
	match jb.button_index:
		JOY_BUTTON_A:
			_act_or_confirm()
		JOY_BUTTON_X:
			pack_screen.open()
		JOY_BUTTON_Y:
			_shortcut(KEY_H)
		JOY_BUTTON_BACK:
			journal_screen.open()
		JOY_BUTTON_LEFT_STICK:
			toggle_skills_panel()
		JOY_BUTTON_RIGHT_STICK:
			town_screen.open(UiKit.as_dict(state.get("townBoard")))
		JOY_BUTTON_LEFT_SHOULDER:
			if is_aiming():
				session.cycle_target()
				refresh()
			else:
				cam_yaw += PI * 0.5
		JOY_BUTTON_RIGHT_SHOULDER:
			cam_yaw -= PI * 0.5
		JOY_BUTTON_LEFT_STICK:
			_shortcut(KEY_X)
		JOY_BUTTON_RIGHT_STICK:
			chase_mode = not chase_mode


## Screen-space step for a key: (x = right, y = away from camera).
func key_dir(k: int) -> Vector2i:
	match k:
		KEY_UP, KEY_W:
			return Vector2i(0, 1)
		KEY_DOWN, KEY_S:
			return Vector2i(0, -1)
		KEY_LEFT, KEY_A:
			return Vector2i(-1, 0)
		KEY_RIGHT, KEY_D:
			return Vector2i(1, 0)
		KEY_Q:
			return Vector2i(-1, 1)
		KEY_E:
			return Vector2i(1, 1)
		KEY_Z:
			return Vector2i(-1, -1)
		KEY_C:
			return Vector2i(1, -1)
	return Vector2i.ZERO


## Held-key walking: poll the same key set every MOVE_REPEAT seconds.
func update_held_movement(delta: float) -> void:
	move_timer -= delta
	if move_timer > 0.0 or modal_open() or is_aiming():
		return
	var held := pad_move
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		held.y += 1
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		held.y -= 1
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		held.x -= 1
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		held.x += 1
	if Input.is_physical_key_pressed(KEY_Q):
		held += Vector2i(-1, 1)
	if Input.is_physical_key_pressed(KEY_E):
		held += Vector2i(1, 1)
	if Input.is_physical_key_pressed(KEY_Z):
		held += Vector2i(-1, -1)
	if Input.is_physical_key_pressed(KEY_C):
		held += Vector2i(1, -1)
	held.x = clampi(held.x, -1, 1)
	held.y = clampi(held.y, -1, 1)
	if held != Vector2i.ZERO:
		auto_kind = ""
		flush_cues()
		do_move(held)
		move_timer = MOVE_REPEAT


# ---------------------------------------------------------------------------
# UI: HUD, log, town panel, dialogue, merchant — all built in code
# ---------------------------------------------------------------------------

func build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.name = "UI"
	add_child(layer)

	# HUD, top-left.
	hud_panel = make_panel()
	hud_panel.position = Vector2(10, 10)
	layer.add_child(hud_panel)
	var hud_box := VBoxContainer.new()
	hud_panel.add_child(hud_box)
	hud_title = make_label()
	hud_title.clip_text = true
	hud_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hud_title.custom_minimum_size.x = 250
	hud_title.add_theme_font_size_override("font_size", 16)
	hud_title.add_theme_color_override("font_color", UI_GOLD)
	hud_box.add_child(hud_title)
	hud_box.custom_minimum_size.x = 250
	hud_box.add_theme_constant_override("separation", 3)
	hp_bar = _make_bar(Color(0.80, 0.22, 0.20))
	hp_text = _bar_row(hud_box, hp_bar)
	mp_bar = _make_bar(Color(0.28, 0.46, 0.88))
	mp_text = _bar_row(hud_box, mp_bar)
	xp_bar = _make_bar(Color(0.86, 0.68, 0.26))
	xp_bar.custom_minimum_size.y = 6
	hud_box.add_child(xp_bar)
	# Spirit companions are parked (run_rules::SPIRIT_COMPANIONS_ENABLED);
	# the bar stays built and hides itself while no companion is bonded.
	companion_bar = _make_bar(Color(0.22, 0.72, 0.66))
	companion_text = _bar_row(hud_box, companion_bar)
	hud_body = make_label()
	hud_body.add_theme_font_size_override("font_size", 13)
	hud_box.add_child(hud_body)
	# Minimap lives at the foot of the same card (toggle with M), so the
	# top-left is one panel that grows and shrinks as a unit.
	minimap_panel = PanelContainer.new()
	minimap_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_box.add_child(minimap_panel)
	minimap_view = MinimapView.new()
	minimap_view.custom_minimum_size = Vector2(250, 96)
	minimap_panel.add_child(minimap_view)

	# Log, bottom-left: the last 8 lines from the snapshot (410px wide so it clears
	# the 570px hotbar at minimum window width 1024x600 with a 24px gap).
	log_panel = make_panel()
	log_panel.anchor_top = 1.0
	log_panel.anchor_bottom = 1.0
	log_panel.offset_left = 10
	log_panel.offset_top = -130
	log_panel.offset_right = 390
	log_panel.offset_bottom = -10
	layer.add_child(log_panel)
	log_label = RichTextLabel.new()
	log_label.bbcode_enabled = true
	log_label.scroll_following = true
	log_label.custom_minimum_size = Vector2(360, 96)
	log_label.add_theme_font_size_override("normal_font_size", 13)
	log_label.add_theme_color_override("default_color", Color(UI_INK, 0.92))
	log_panel.add_child(log_label)

	# Compact Quest Tracker, top-right.
	quest_panel = make_panel()
	quest_panel.anchor_left = 1.0
	quest_panel.anchor_right = 1.0
	quest_panel.offset_left = -270
	quest_panel.offset_right = -10
	quest_panel.offset_top = 10
	quest_panel.offset_bottom = 48
	layer.add_child(quest_panel)
	quest_box = VBoxContainer.new()
	quest_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	quest_box.add_theme_constant_override("separation", 3)
	quest_panel.add_child(quest_box)

	# Hover card, under the quest tracker. It never takes the click.
	look_panel = make_panel()
	look_panel.anchor_left = 1.0
	look_panel.anchor_right = 1.0
	look_panel.offset_left = -280
	look_panel.offset_right = -10
	look_panel.offset_top = 10
	look_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	look_panel.visible = false
	layer.add_child(look_panel)
	look_label = make_label()
	look_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	look_label.custom_minimum_size.x = 250
	look_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	look_panel.add_child(look_label)

	# Compact HUD Action Bar, bottom-right above hotbar.
	action_bar_panel = make_panel()
	action_bar_panel.anchor_left = 1.0
	action_bar_panel.anchor_right = 1.0
	action_bar_panel.anchor_top = 1.0
	action_bar_panel.anchor_bottom = 1.0
	action_bar_panel.offset_left = -470
	action_bar_panel.offset_right = -10
	action_bar_panel.offset_top = -98
	action_bar_panel.offset_bottom = -72
	var ab_sb := StyleBoxEmpty.new()
	action_bar_panel.add_theme_stylebox_override("panel", ab_sb)
	layer.add_child(action_bar_panel)
	var ab_row := HBoxContainer.new()
	ab_row.add_theme_constant_override("separation", 3)
	ab_row.alignment = BoxContainer.ALIGNMENT_CENTER
	action_bar_panel.add_child(ab_row)
	# Heal (H), Rest (R), Map (M) stay on their keys and in the pause list.
	var actions: Array = [
		["I Pack", "Pack (I)", func() -> void: pack_screen.open()],
		["K Skills", "Skills (K)", func() -> void: toggle_skills_panel()],
		["J Journal", "Journal & Lore (J)", func() -> void: journal_screen.open()],
		["T Town", "Oakhaven Town (T)", func() -> void: town_screen.open(UiKit.as_dict(state.get("townBoard")))],
		["X Explore", "Auto-Explore (X)", func() -> void: _shortcut(KEY_X)],
		["Esc Menu", "Pause & Options (Esc)", func() -> void: _open_pause()],
	]
	for a_var: Variant in actions:
		var triple: Array = a_var as Array
		var b := make_button(str(triple[0]))
		b.tooltip_text = str(triple[1])
		b.flat = true
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Color(UI_INK, 0.75))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(triple[2] as Callable)
		ab_row.add_child(b)

	# Contextual [F] proximity prompt / Aim banner, bottom-centre.
	prompt_pill_panel = make_panel()
	prompt_pill_panel.anchor_left = 0.5
	prompt_pill_panel.anchor_right = 0.5
	prompt_pill_panel.anchor_top = 1.0
	prompt_pill_panel.anchor_bottom = 1.0
	prompt_pill_panel.offset_left = -220
	prompt_pill_panel.offset_right = 220
	prompt_pill_panel.offset_top = -196
	prompt_pill_panel.offset_bottom = -162
	prompt_pill_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_pill_panel.visible = false
	layer.add_child(prompt_pill_panel)
	prompt_pill_label = make_label()
	prompt_pill_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_pill_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # the aim line wraps upward
	prompt_pill_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	prompt_pill_label.add_theme_font_size_override("font_size", 14)
	prompt_pill_label.add_theme_color_override("font_color", UI_GOLD)
	prompt_pill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_pill_panel.add_child(prompt_pill_label)

	# Death summary modal, centred.
	death_panel = make_panel()
	death_panel.anchor_left = 0.5
	death_panel.anchor_right = 0.5
	death_panel.anchor_top = 0.5
	death_panel.anchor_bottom = 0.5
	death_panel.offset_left = -250
	death_panel.offset_right = 250
	death_panel.offset_top = -125
	death_panel.offset_bottom = 125
	layer.add_child(death_panel)
	var d_box := VBoxContainer.new()
	d_box.add_theme_constant_override("separation", 10)
	death_panel.add_child(d_box)
	var d_head := make_label()
	d_head.text = "You Woke in Oakhaven"
	d_head.add_theme_font_size_override("font_size", 20)
	d_head.add_theme_color_override("font_color", Color(0.95, 0.48, 0.44))
	d_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	d_box.add_child(d_head)
	death_label = make_label()
	death_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	death_label.custom_minimum_size = Vector2(460, 0)
	death_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	d_box.add_child(death_label)
	var d_ok := make_button("Rise Again  (Enter)")
	d_ok.pressed.connect(func() -> void:
		death_panel.hide()
		_sync_chrome())
	d_box.add_child(d_ok)
	death_panel.hide()

	# Dialogue panel, bottom-centre.
	dialogue_panel = make_panel()
	dialogue_panel.anchor_left = 0.5
	dialogue_panel.anchor_right = 0.5
	dialogue_panel.anchor_top = 1.0
	dialogue_panel.anchor_bottom = 1.0
	dialogue_panel.offset_left = -330
	dialogue_panel.offset_right = 330
	dialogue_panel.offset_top = -220
	dialogue_panel.offset_bottom = -92
	dialogue_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN # long choices grow up, never under the hotbar
	layer.add_child(dialogue_panel)
	var dlg_box := VBoxContainer.new()
	dlg_box.add_theme_constant_override("separation", 6)
	dialogue_panel.add_child(dlg_box)
	var dlg_head := HBoxContainer.new()
	dlg_head.add_theme_constant_override("separation", 12)
	dlg_box.add_child(dlg_head)
	dialogue_portrait = TextureRect.new()
	dialogue_portrait.custom_minimum_size = Vector2(88, 88)
	dialogue_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dialogue_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	dialogue_portrait.visible = false
	dlg_head.add_child(dialogue_portrait)
	var dlg_text_col := VBoxContainer.new()
	dlg_text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dlg_text_col.add_theme_constant_override("separation", 4)
	dlg_head.add_child(dlg_text_col)
	dialogue_speaker_label = make_label()
	dialogue_speaker_label.add_theme_font_size_override("font_size", 17)
	dialogue_speaker_label.add_theme_color_override("font_color", UI_GOLD)
	dlg_text_col.add_child(dialogue_speaker_label)
	dialogue_label = make_label()
	dialogue_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_label.custom_minimum_size = Vector2(480, 0)
	dlg_text_col.add_child(dialogue_label)
	dialogue_choices = VBoxContainer.new()
	dlg_box.add_child(dialogue_choices)
	var dlg_close := make_button("Close  (Esc)")
	dlg_close.pressed.connect(_on_dialogue_close)
	dlg_box.add_child(dlg_close)
	dialogue_panel.hide()

	# Skill hotbar, bottom-right: keys 1-5.
	hotbar_panel = make_panel()
	hotbar_panel.anchor_left = 1.0
	hotbar_panel.anchor_right = 1.0
	hotbar_panel.anchor_top = 1.0
	hotbar_panel.anchor_bottom = 1.0
	hotbar_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hotbar_panel.offset_left = -470
	hotbar_panel.offset_right = -10
	hotbar_panel.offset_top = -68
	hotbar_panel.offset_bottom = -10
	layer.add_child(hotbar_panel)
	hotbar_box = HBoxContainer.new()
	hotbar_box.add_theme_constant_override("separation", 6)
	hotbar_panel.add_child(hotbar_box)

	# Skills panel (K), centred.
	skills_panel = make_panel()
	skills_panel.anchor_left = 0.5
	skills_panel.anchor_right = 0.5
	skills_panel.anchor_top = 0.5
	skills_panel.anchor_bottom = 0.5
	skills_panel.offset_left = -330
	skills_panel.offset_right = 330
	skills_panel.offset_top = -270
	skills_panel.offset_bottom = 270
	layer.add_child(skills_panel)
	var sk_wrap := VBoxContainer.new()
	sk_wrap.add_theme_constant_override("separation", 8)
	skills_panel.add_child(sk_wrap)
	var sk_scroll := ScrollContainer.new()
	sk_scroll.custom_minimum_size = Vector2(640, 476)
	sk_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sk_wrap.add_child(sk_scroll)
	skills_box = VBoxContainer.new()
	skills_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sk_scroll.add_child(skills_box)
	var sk_close := make_button("Close  (K / Esc)")
	sk_close.pressed.connect(func() -> void: skills_panel.hide())
	sk_wrap.add_child(sk_close)
	skills_panel.hide()

	# Merchant modal, centred.
	merchant_panel = make_panel()
	merchant_panel.anchor_left = 0.5
	merchant_panel.anchor_right = 0.5
	merchant_panel.anchor_top = 0.5
	merchant_panel.anchor_bottom = 0.5
	merchant_panel.offset_left = -300
	merchant_panel.offset_right = 300
	merchant_panel.offset_top = -200
	merchant_panel.offset_bottom = 180
	layer.add_child(merchant_panel)
	var mer_box := VBoxContainer.new()
	merchant_panel.add_child(mer_box)
	merchant_title = make_label()
	merchant_title.add_theme_font_size_override("font_size", 18)
	merchant_title.add_theme_color_override("font_color", UI_GOLD)
	mer_box.add_child(merchant_title)
	var mer_scroll := UiKit.scroll()
	mer_scroll.custom_minimum_size = Vector2(520, 260)
	mer_box.add_child(mer_scroll)
	merchant_rows = VBoxContainer.new()
	merchant_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mer_scroll.add_child(merchant_rows)
	var mer_close := make_button("Close")
	mer_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	mer_close.pressed.connect(func() -> void: merchant_panel.hide())
	mer_box.add_child(mer_close)
	merchant_panel.hide()


func build_screens() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Screens"
	layer.layer = 5
	add_child(layer)
	_toast = make_label()
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toast.offset_top = 96
	_toast.add_theme_font_size_override("font_size", 19)
	_toast.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.02))
	_toast.add_theme_constant_override("outline_size", 8)
	_toast.modulate.a = 0.0
	layer.add_child(_toast)
	pack_screen = PackScreen.new()
	layer.add_child(pack_screen)
	pack_screen.setup(session, ui_theme(), make_panel())
	pack_screen.acted.connect(_on_pack_acted)
	journal_screen = JournalScreen.new()
	layer.add_child(journal_screen)
	journal_screen.setup(session, ui_theme(), make_panel())
	town_screen = TownScreen.new()
	layer.add_child(town_screen)
	town_screen.setup(ui_theme(), make_panel())
	ending_screen = EndingScreen.new()
	layer.add_child(ending_screen)
	ending_screen.setup(session, ui_theme(), make_panel())
	ending_screen.ascend.connect(_on_ascend)
	pause_menu = PauseMenu.new()
	layer.add_child(pause_menu)
	pause_menu.setup(ui_theme(), make_panel())
	pause_menu.save_requested.connect(func() -> void:
		autosave()
		pause_menu.note("Saved."))
	pause_menu.title_requested.connect(_on_quit_to_title)
	pause_menu.ending_requested.connect(func() -> void: ending_screen.open())


func _on_pack_acted(r: Dictionary) -> void:
	if UiKit.as_flag(r.get("ok")):
		var ev := str(r.get("event", "none"))
		if ev != "none":
			pack_screen.hide() # something happened in the world: show it
		handle_event(ev)
		refresh()


func _on_ascend() -> void:
	if session.ascend():
		reset_view()
		autosave()
		toast("A new cycle begins.")


func _on_quit_to_title() -> void:
	autosave()
	show_title()


func _open_screen_for_capture(which: String) -> void:
	match which:
		"pack":
			pack_screen.open()
		"journal":
			journal_screen.open()
		"town":
			town_screen.open(UiKit.as_dict(state.get("townBoard")))
		"lot":
			handle_event(session.interact())
		"pause":
			_open_pause()
		"ending":
			if session.has_method("debug_finish_story"):
				session.call("debug_finish_story")
			ending_screen.open()
		"shop":
			open_merchant("torin")


# Storybook UI skin: walnut-timber panels with a brass edge, cream
# parchment text, serif type. One Theme shared by every in-game panel.
const UI_INK := Color(0.96, 0.91, 0.80)
const UI_GOLD := Color(0.95, 0.78, 0.42)
const UI_BRASS := Color(0.72, 0.55, 0.28)
var _ui_theme: Theme

func ui_theme() -> Theme:
	if _ui_theme != null:
		return _ui_theme
	var t := Theme.new()
	var body := SystemFont.new()
	body.font_names = PackedStringArray(["Palatino", "Book Antiqua", "Georgia", "serif"])
	t.default_font = body
	t.default_font_size = 15
	t.set_color("font_color", "Label", UI_INK)
	t.set_color("default_color", "RichTextLabel", UI_INK)
	for st: String in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		match st:
			"hover":
				sb.bg_color = Color(0.42, 0.28, 0.14, 0.95)
			"pressed":
				sb.bg_color = Color(0.30, 0.19, 0.09, 0.95)
			"disabled":
				sb.bg_color = Color(0.18, 0.14, 0.11, 0.7)
			"focus":
				sb.bg_color = Color(0, 0, 0, 0)
			_:
				sb.bg_color = Color(0.30, 0.20, 0.11, 0.92)
		sb.border_color = UI_BRASS if st != "disabled" else Color(UI_BRASS, 0.35)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		t.set_stylebox(StringName(st), &"Button", sb)
	t.set_color("font_color", "Button", UI_INK)
	t.set_color("font_hover_color", "Button", Color(1.0, 0.95, 0.82))
	t.set_color("font_disabled_color", "Button", Color(UI_INK, 0.4))
	_style_sliders(t)
	_style_scrollbars(t)
	_style_checks(t)
	_ui_theme = t
	return t


## Walnut track, brass fill, a brass disc for the grabber.
func _style_sliders(t: Theme) -> void:
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.10, 0.07, 0.04, 1.0)
	track.set_corner_radius_all(3)
	track.content_margin_top = 5
	track.content_margin_bottom = 5
	t.set_stylebox(&"slider", &"HSlider", track)
	var fill := StyleBoxFlat.new()
	fill.bg_color = UI_BRASS
	fill.set_corner_radius_all(3)
	t.set_stylebox(&"grabber_area", &"HSlider", fill)
	var hi := fill.duplicate() as StyleBoxFlat
	hi.bg_color = UI_GOLD
	t.set_stylebox(&"grabber_area_highlight", &"HSlider", hi)
	t.set_icon(&"grabber", &"HSlider", _disc_icon(UI_BRASS, 16))
	t.set_icon(&"grabber_highlight", &"HSlider", _disc_icon(UI_GOLD, 16))
	t.set_icon(&"grabber_disabled", &"HSlider", _disc_icon(Color(UI_BRASS, 0.4), 16))
	t.set_constant(&"center_grabber", &"HSlider", 1)


func _style_scrollbars(t: Theme) -> void:
	var blank := ImageTexture.create_from_image(Image.create(1, 1, false, Image.FORMAT_RGBA8))
	for kind: StringName in [&"VScrollBar", &"HScrollBar"]:
		var track := StyleBoxFlat.new()
		track.bg_color = Color(0.08, 0.05, 0.03, 0.95)
		track.set_corner_radius_all(4)
		track.set_content_margin_all(2.0)
		t.set_stylebox(&"scroll", kind, track)
		var grab := StyleBoxFlat.new()
		grab.bg_color = UI_BRASS
		grab.set_corner_radius_all(4)
		grab.content_margin_left = 4
		grab.content_margin_right = 4
		grab.content_margin_top = 4
		grab.content_margin_bottom = 4
		t.set_stylebox(&"grabber", kind, grab)
		var hi := grab.duplicate() as StyleBoxFlat
		hi.bg_color = UI_GOLD
		t.set_stylebox(&"grabber_highlight", kind, hi)
		t.set_stylebox(&"grabber_pressed", kind, hi)
		for icon_name: StringName in [&"increment", &"decrement", &"increment_highlight", &"decrement_highlight", &"increment_pressed", &"decrement_pressed"]:
			t.set_icon(icon_name, kind, blank)


## CheckBox inherits Button's full-width bars unless those styles are cleared.
func _style_checks(t: Theme) -> void:
	for st: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box := StyleBoxFlat.new()
		box.draw_center = false
		box.content_margin_top = 2
		box.content_margin_bottom = 2
		box.content_margin_left = 2
		box.content_margin_right = 6
		t.set_stylebox(StringName(st), &"CheckBox", box)
	var focus := StyleBoxFlat.new()
	focus.draw_center = false
	focus.border_color = UI_BRASS
	focus.set_border_width_all(1)
	focus.set_corner_radius_all(3)
	focus.set_content_margin_all(2.0)
	t.set_stylebox(&"focus", &"CheckBox", focus)
	t.set_icon(&"checked", &"CheckBox", _check_icon(true, 1.0))
	t.set_icon(&"unchecked", &"CheckBox", _check_icon(false, 1.0))
	t.set_icon(&"checked_disabled", &"CheckBox", _check_icon(true, 0.4))
	t.set_icon(&"unchecked_disabled", &"CheckBox", _check_icon(false, 0.4))
	t.set_color(&"font_color", &"CheckBox", UI_INK)
	t.set_color(&"font_hover_color", &"CheckBox", Color(1.0, 0.95, 0.82))
	t.set_color(&"font_pressed_color", &"CheckBox", UI_INK)
	t.set_color(&"font_disabled_color", &"CheckBox", Color(UI_INK, 0.4))
	t.set_constant(&"h_separation", &"CheckBox", 8)


func _disc_icon(fill: Color, diameter: int) -> ImageTexture:
	var img := Image.create(diameter, diameter, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Vector2(float(diameter - 1) * 0.5, float(diameter - 1) * 0.5)
	var radius := c.x - 0.5
	for yy: int in diameter:
		for xx: int in diameter:
			var d := Vector2(float(xx), float(yy)).distance_to(c)
			if d <= radius + 0.6:
				var a := clampf(radius - d + 0.8, 0.0, 1.0) * fill.a
				img.set_pixel(xx, yy, Color(fill.r, fill.g, fill.b, a))
	return ImageTexture.create_from_image(img)


func _check_icon(on: bool, alpha: float) -> ImageTexture:
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	var ink := Color(0.10, 0.07, 0.04, alpha)
	var edge := Color(UI_BRASS.r, UI_BRASS.g, UI_BRASS.b, alpha)
	img.fill(ink)
	for i: int in 18:
		img.set_pixel(i, 0, edge)
		img.set_pixel(i, 17, edge)
		img.set_pixel(0, i, edge)
		img.set_pixel(17, i, edge)
	if on:
		var mark := Color(UI_GOLD.r, UI_GOLD.g, UI_GOLD.b, alpha)
		var pts: Array[Vector2i] = [
			Vector2i(4, 9), Vector2i(5, 10), Vector2i(6, 11), Vector2i(7, 12),
			Vector2i(8, 11), Vector2i(9, 10), Vector2i(10, 9), Vector2i(11, 8),
			Vector2i(12, 7), Vector2i(13, 6),
		]
		for p: Vector2i in pts:
			img.set_pixel(p.x, p.y, mark)
			if p.y > 1:
				img.set_pixel(p.x, p.y - 1, mark)
	return ImageTexture.create_from_image(img)


## World chrome stays off while a panel is open. Skills and the shop live on
## the same layer as the HUD, so the layer itself stays up.
func _sync_chrome() -> void:
	var on := title_screen == null and not modal_open()
	if hud_panel != null:
		hud_panel.visible = on
	if log_panel != null:
		log_panel.visible = on
	if hotbar_panel != null:
		hotbar_panel.visible = on
	if action_bar_panel != null:
		action_bar_panel.visible = on
	if minimap_panel != null:
		minimap_panel.visible = on and minimap_enabled
		hud_panel.reset_size()
	if prompt_pill_panel != null and not on:
		prompt_pill_panel.visible = false
	if quest_panel == null:
		return
	if on and quest_box.get_child_count() > 0:
		quest_panel.show()
	else:
		quest_panel.hide()


func update_prompt_pill() -> void:
	if prompt_pill_panel == null or prompt_pill_label == null:
		return
	if title_screen != null or modal_open() or state.is_empty():
		prompt_pill_panel.hide()
		return
	if is_aiming():
		var armed := str(state.get("armedSkill", "")).replace("_", " ").capitalize()
		prompt_pill_label.text = "Aiming %s — [Tab] Cycle · [WASD] Move · [F / Click] Cast · [Esc] Cancel" % armed
		prompt_pill_label.add_theme_color_override("font_color", Color(1.0, 0.90, 0.45))
		prompt_pill_panel.show()
		return
	var hint_v: Variant = state.get("interactHint")
	if hint_v is String and (hint_v as String) != "":
		prompt_pill_label.text = "[F] " + (hint_v as String)
		prompt_pill_label.add_theme_color_override("font_color", UI_GOLD)
		prompt_pill_panel.show()
		return
	prompt_pill_panel.hide()


func _show_death_summary() -> void:
	if death_panel == null or death_label == null:
		return
	var d_v: Variant = state.get("lastDeath")
	var zone_name := "the dungeon"
	var dropped: Array = []
	var gold_lost := 0
	if d_v is Dictionary:
		var d: Dictionary = d_v
		zone_name = str(d.get("zoneName", "the dungeon"))
		dropped = d.get("dropped", []) as Array
		gold_lost = _as_int(d.get("goldLost", 0))
	var body := "You fell in %s and woke back in Oakhaven.\n\nYour gear, XP, and rebuilt town endure." % zone_name
	if gold_lost > 0:
		body += "\nGold lost in the fall: %dg." % gold_lost
	if not dropped.is_empty():
		var names: PackedStringArray = []
		for n_v: Variant in dropped:
			names.append(str(n_v))
		body += "\n\nUnbanked town items dropped where you fell:\n• " + "\n• ".join(names) + "\nReturn to %s to reclaim them." % zone_name
	death_label.text = body
	death_panel.show()
	_sync_chrome()


## Brass square on the tile under the mouse, and a card when that tile
## has a name. Fog and the first frames (no mouse yet) stay clear, so a
## smoke capture does not grow a card.
func _update_look() -> void:
	if look_marker == null or look_panel == null:
		return
	if not _look_armed or title_screen != null or modal_open() or state.is_empty() or camera == null:
		_hide_look()
		return
	if get_viewport().gui_get_hovered_control() != null:
		_hide_look()
		return
	var at := get_viewport().get_mouse_position()
	var from := camera.project_ray_origin(at)
	var dir := camera.project_ray_normal(at)
	if absf(dir.y) < 0.001:
		_hide_look()
		return
	var zone: Dictionary = state["zone"]
	var tiles: Array = zone.get("tiles", []) as Array
	var map_h := tiles.size()
	var map_w := 0
	if map_h > 0 and tiles[0] is Array:
		map_w = (tiles[0] as Array).size()
	var zid := str(zone.get("id", ""))
	var tile := OakhavenDiorama.click_tile(zid, map_w, map_h, from, dir)
	if tile.x < 0 or tile.y < 0 or tile.x >= map_w or tile.y >= map_h or Look.sight(zone, tile.x, tile.y) == 0:
		_hide_look()
		return
	var elev := OakhavenDiorama.tile_elevation(zid, tile.x, tile.y)
	var marker_y := elev + 0.06
	if tile.y >= 0 and tile.y < tiles.size():
		var row: Array = tiles[tile.y] as Array
		if tile.x >= 0 and tile.x < row.size():
			var k := str(row[tile.x])
			if TALL_HEIGHTS.has(k) and not uses_prop_model(k, zid):
				marker_y = elev + _as_float(TALL_HEIGHTS[k]) + 0.05
	look_marker.position = Vector3(float(tile.x), marker_y, float(tile.y))
	look_marker.visible = true
	var text := Look.blurb(zone, state.get("player", {}) as Dictionary, tile.x, tile.y)
	if text == "":
		look_panel.hide()
		return
	look_label.text = text
	var top := 10.0
	if quest_panel != null and quest_panel.visible:
		top = quest_panel.offset_bottom + 8.0
	look_panel.offset_top = top
	var visual_lines := 0
	for ln: String in text.split("\n"):
		visual_lines += maxi(1, ceili(float(ln.length()) / 28.0))
	look_panel.offset_bottom = top + 20.0 + float(visual_lines) * 22.0
	look_panel.show()


func _hide_look() -> void:
	if look_marker != null:
		look_marker.visible = false
	if look_panel != null:
		look_panel.hide()


func make_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme = ui_theme()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.085, 0.05, 0.97)
	sb.border_color = UI_BRASS
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(9)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 3)
	sb.set_content_margin_all(12.0)
	p.add_theme_stylebox_override("panel", sb)
	return p


func make_label() -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", 15)
	l.add_theme_color_override("font_color", UI_INK)
	return l


func make_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 14)
	b.pressed.connect(play_sfx.bind("ui_click"))
	return b


func update_hud() -> void:
	var zone: Dictionary = state["zone"]
	var pl: Dictionary = state["player"]
	var derived: Dictionary = state.get("derived", {}) as Dictionary
	hud_title.text = str(zone["name"])
	var max_hp := _as_int(derived.get("maxHp", pl.get("maxHp", 1)), 1)
	var max_mp := _as_int(derived.get("maxMana", pl.get("maxMana", 0)))
	var cur_hp := _as_int(pl["hp"])
	var cur_mp := _as_int(pl["mana"])
	_fill(hp_bar, hp_text, "HP", cur_hp, max_hp)
	_fill(mp_bar, mp_text, "MP", cur_mp, max_mp)
	xp_bar.max_value = maxi(1, _as_int(pl.get("xpToNext", 1), 1))
	xp_bar.value = _as_int(pl.get("xp", 0))
	# ATK/DEF and the rest live in the pack (I); the card keeps level and gold.
	var lines: PackedStringArray = ["Lv %d  ·  %d gold" % [_as_int(pl["level"]), _as_int(pl["gold"])]]
	var cycle := _as_int(state.get("cycle", 0))
	if cycle > 0:
		lines[0] += "   Cycle %d" % cycle
	var sts: PackedStringArray = []
	for st_var: Variant in (pl.get("statuses", []) as Array):
		var st: Dictionary = st_var as Dictionary
		sts.append("%s %dt" % [str(st["kind"]).capitalize(), _as_int(st["turns"])])
	if not sts.is_empty():
		lines.append(", ".join(sts))
	var comp_var: Variant = pl.get("companion")
	var has_comp := comp_var is Dictionary
	companion_bar.get_parent().set("visible", has_comp)
	if has_comp:
		var comp: Dictionary = comp_var as Dictionary
		var cd := _as_int(comp.get("respawnCooldown", 0))
		_fill(companion_bar, companion_text, str(comp.get("name", "Companion")), _as_int(comp.get("hp", 0)), _as_int(comp.get("maxHp", 1), 1))
		if cd > 0:
			companion_text.text = "%s reforms in %d" % [str(comp.get("name", "Companion")), cd]
	if _as_bool(zone.get("isTown", false)) and str(zone["id"]) == "oakhaven":
		lines.append(_town_line())
	var carried: Array = state.get("carriedTownTags", []) as Array
	if not carried.is_empty():
		var tags: PackedStringArray = []
		for t_v: Variant in carried:
			tags.append(str(t_v).replace("_", " ").capitalize())
		lines.append("⚠ %d unbanked for Oakhaven — return alive" % tags.size())
	var points: PackedStringArray = []
	if _as_int(pl.get("skillPoints", 0)) > 0:
		points.append("%d skill (K)" % _as_int(pl.get("skillPoints", 0)))
	if _as_int(pl.get("attributePoints", 0)) > 0:
		points.append("%d attr (I)" % _as_int(pl.get("attributePoints", 0)))
	if not points.is_empty():
		lines.append("✦ To spend: " + "  ".join(points))
	hud_body.text = "\n".join(lines)
	hud_panel.reset_size() # shrink back when a line goes away


## One quiet line in town; the T screen has the rest.
func _town_line() -> String:
	var board := UiKit.as_dict(state.get("townBoard"))
	if UiKit.as_flag(board.get("complete")):
		return "Oakhaven  tier %d, population %d   (T)" % [_as_int(board.get("tier")), _as_int(board.get("population"))]
	if UiKit.as_flag(board.get("canBuild")):
		return "Torin can rebuild: choose a staked lot   (T)"
	var have := 1 if UiKit.as_flag(board.get("heartcoal")) else 0
	for p_v: Variant in UiKit.as_list(board.get("pieces")):
		have += 1 if UiKit.as_flag(UiKit.as_dict(p_v)["found"]) else 0
	return "Torin's forge  %d of 4 found   (T)" % have


func _make_bar(color: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 19)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.05, 0.035, 0.025, 0.95)
	back.set_corner_radius_all(4)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(4)
	b.add_theme_stylebox_override("background", back)
	b.add_theme_stylebox_override("fill", fill)
	return b


func _bar_row(parent: Control, bar: ProgressBar) -> Label:
	var holder := MarginContainer.new()
	parent.add_child(holder)
	holder.add_child(bar)
	var l := make_label()
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02))
	l.add_theme_constant_override("outline_size", 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	holder.add_child(l)
	return l


func _fill(bar: ProgressBar, text: Label, label_text: String, cur: int, maxv: int) -> void:
	bar.max_value = maxi(1, maxv)
	bar.value = cur
	text.text = "%s  %d / %d" % [label_text, cur, maxv]


func text_bar(cur: int, maxv: int, width: int = 14) -> String:
	var filled := 0
	if maxv > 0:
		filled = clampi(roundi(float(cur) / float(maxv) * float(width)), 0, width)
	return "█".repeat(filled) + "░".repeat(width - filled)


const LOG_LINES := 5 # the J journal keeps the story; the HUD log is just the last few beats


func update_log() -> void:
	var lines: PackedStringArray = []
	var all_log: Array = state.get("log", []) as Array
	for l_v: Variant in all_log.slice(maxi(0, all_log.size() - LOG_LINES)):
		var raw := str(l_v)
		var esc := raw.replace("[", "[lb]")
		var low := raw.to_lower()
		var col := "#f5e8cc"
		if "critical" in low or "healed" in low or "drank " in low or "population " in low or "oakhaven stirs" in low:
			col = "#7ae08c"
		elif "hits you" in low or "strikes you" in low or "fell" in low or "trap" in low or "burst" in low or "burns" in low or "bleeds" in low or "poison" in low or "sealed while" in low:
			col = "#f26b6b"
		elif "picked up" in low or "gold" in low or "level" in low or "banked" in low or "quest" in low or "bought" in low or "tempered" in low:
			col = "#f2c96b"
		elif "lance" in low or "nova" in low or "waystone" in low or "stele" in low or "arcane" in low or "shadowstep" in low:
			col = "#7cc4ff"
		lines.append("[color=%s]%s[/color]" % [col, esc])
	log_label.text = "\n".join(lines)
	# The panel tracks the text. One welcome line stays short; a full
	# eight-line fight still fits, wrapped lines included.
	var content := log_label.get_content_height()
	if content < 8:
		content = 22 * maxi(lines.size(), 1)
	var h := clampi(content + 24, 48, 140)
	var panel := log_label.get_parent() as Control
	if panel != null:
		panel.offset_top = -10 - h


func rebuild_quest_tracker() -> void:
	var sig := JSON.stringify(state.get("questTracker", []))
	if sig == _last_quests:
		return
	_last_quests = sig
	clear_children(quest_box)
	var rows: Array = state.get("questTracker", []) as Array
	if rows.is_empty():
		quest_panel.hide()
		return
	if not modal_open():
		quest_panel.show()
	var has_active := false
	for r_var: Variant in rows:
		var r: Dictionary = r_var as Dictionary
		if str(r.get("status", "")) != "lead":
			has_active = true
			break
	var head := make_label()
	head.add_theme_font_size_override("font_size", 15)
	head.add_theme_color_override("font_color", UI_GOLD)
	head.text = "Active Quests" if has_active else "Oakhaven Leads"
	quest_box.add_child(head)
	for i: int in mini(rows.size(), 4):
		var r: Dictionary = rows[i] as Dictionary
		var status := str(r.get("status", "lead"))
		var icon := "★" if status == "turnin" else ("•" if status == "active" else "›")
		var title_l := make_label()
		title_l.add_theme_font_size_override("font_size", 13)
		title_l.add_theme_color_override("font_color", Color(1.0, 0.90, 0.42) if status == "turnin" else UI_INK)
		title_l.text = "%s %s" % [icon, str(r.get("title", ""))]
		quest_box.add_child(title_l)
		var hint_txt := str(r.get("hint", ""))
		if hint_txt != "":
			var hint_l := make_label()
			hint_l.add_theme_font_size_override("font_size", 11)
			hint_l.add_theme_color_override("font_color", Color(0.80, 0.76, 0.68))
			hint_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			hint_l.custom_minimum_size = Vector2(236, 0)
			hint_l.text = "  " + hint_txt
			quest_box.add_child(hint_l)
	var qh := quest_panel.get_combined_minimum_size().y
	if qh < 40.0:
		qh = 36.0 + float(quest_box.get_child_count()) * 20.0
	quest_panel.offset_bottom = quest_panel.offset_top + qh


func _apply_unlit_capture_mode() -> void:
	sun.visible = false
	for c: Node in landmarks_root.get_children():
		if c is OmniLight3D:
			(c as OmniLight3D).visible = false
	var we := $WorldEnvironment as WorldEnvironment
	var env := we.environment
	env.fog_enabled = false
	env.glow_enabled = false
	env.ambient_light_color = Color(0.85, 0.85, 0.85)
	env.ambient_light_energy = 0.85


# ---------------------------------------------------------------------------
# Dialogue + merchant panels
# ---------------------------------------------------------------------------

func open_dialogue(_npc_id: String) -> void:
	render_dialogue()


## Render the session's current dialogue node (real npcs.rs trees via the
## bridge): speaker, text, and one button per condition-visible choice.
func render_dialogue() -> void:
	var parsed: Variant = JSON.parse_string(session.dialogue_json())
	if not (parsed is Dictionary):
		dialogue_panel.hide()
		return
	var node: Dictionary = parsed
	# A missing speaker is JSON null. str(null) is the literal "<null>".
	var speaker := _as_text(node.get("speakerName"))
	var head := _as_text(node.get("name"), "Someone")
	if speaker != "":
		head = speaker
	var title := _as_text(node.get("title"))
	if title != "":
		head += " — " + title
	dialogue_speaker_label.text = head
	dialogue_label.text = _as_text(node.get("text"))
	var npc_id := _as_text(node.get("npcId"))
	var port_path := str(PORTRAITS.get(npc_id, ""))
	if port_path != "" and ResourceLoader.exists(port_path):
		dialogue_portrait.texture = load(port_path) as Texture2D
		dialogue_portrait.show()
	else:
		dialogue_portrait.hide()
	clear_children(dialogue_choices)
	_dialogue_choice_ids.clear()
	var c_idx := 0
	for c_var: Variant in (node.get("choices", []) as Array):
		var choice: Dictionary = c_var as Dictionary
		c_idx += 1
		var cid := str(choice.get("id", ""))
		_dialogue_choice_ids.append(cid)
		var lbl := "[%d] %s" % [c_idx, str(choice.get("label", "..."))]
		var chk_v: Variant = choice.get("check")
		if chk_v is Dictionary:
			var chk: Dictionary = chk_v
			var ok := _as_bool(chk.get("met", false))
			var tag := "[%s %d]" % [str(chk.get("attr", "")), _as_int(chk.get("min", 0))]
			var raw_label := str(choice.get("label", ""))
			if raw_label.begins_with(tag):
				# The line already names the check: mark it, don't repeat it.
				lbl = "[%d] %s %s%s" % [c_idx, tag, "✓" if ok else "✗", raw_label.trim_prefix(tag)]
			else:
				lbl += "  [%s %d %s]" % [str(chk.get("attr", "")), _as_int(chk.get("min", 0)), "✓" if ok else "✗"]
		var b := make_button(lbl)
		b.pressed.connect(_on_dialogue_choice.bind(cid))
		dialogue_choices.add_child(b)
	dialogue_panel.show()
	UiKit.focus_first(dialogue_choices)


func _on_dialogue_choice(choice_id: String) -> void:
	var ev: String = session.choose_dialogue(choice_id)
	if ev.begins_with("merchant:"):
		dialogue_panel.hide()
		refresh()
		open_merchant(ev.trim_prefix("merchant:"))
		return
	refresh()
	# Still talking (advanced node / failed check) or done?
	if str(JSON.parse_string(session.dialogue_json())) == "<null>":
		dialogue_panel.hide()
	else:
		render_dialogue()


func _on_dialogue_close() -> void:
	session.close_dialogue()
	session.close_prompt()
	prompt_open = false
	dialogue_panel.hide()
	refresh()


## World-tile prompt (vault door / seal door / waystone) from the core,
## shown in the dialogue panel: title, subtitle, body, one button per option
## (disabled options render disabled; the core also refuses them).
func render_prompt() -> void:
	var parsed: Variant = JSON.parse_string(session.prompt_json())
	if not (parsed is Dictionary):
		prompt_open = false
		dialogue_panel.hide()
		return
	var p: Dictionary = parsed
	prompt_open = true
	dialogue_portrait.hide()
	var p_sub := _as_text(p.get("subtitle"))
	dialogue_speaker_label.text = _as_text(p.get("title")) + (" — " + p_sub if p_sub != "" else "")
	dialogue_label.text = _as_text(p.get("body"))
	clear_children(dialogue_choices)
	_dialogue_choice_ids.clear()
	var o_idx := 0
	for o_var: Variant in (p.get("options", []) as Array):
		var opt: Dictionary = o_var as Dictionary
		o_idx += 1
		var oid := str(opt.get("id", ""))
		_dialogue_choice_ids.append(oid)
		var b := make_button("[%d] %s" % [o_idx, str(opt.get("label", "..."))])
		b.disabled = _as_bool(opt.get("disabled", false))
		b.pressed.connect(_on_prompt_choice.bind(str(opt.get("id", ""))))
		dialogue_choices.add_child(b)
	dialogue_panel.show()
	UiKit.focus_first(dialogue_choices)


func _on_prompt_choice(option_id: String) -> void:
	var ev: String = session.choose_prompt(option_id)
	refresh()
	handle_event(ev)
	if str(JSON.parse_string(session.prompt_json())) == "<null>":
		prompt_open = false
		dialogue_panel.hide()


func open_merchant(merchant_id: String) -> void:
	current_merchant_id = merchant_id
	merchant_title.text = merchant_id.capitalize() + "'s wares"
	rebuild_merchant_rows()
	merchant_panel.show()
	UiKit.focus_first(merchant_rows)


func rebuild_merchant_rows() -> void:
	clear_children(merchant_rows)
	var gold := _as_int((state.get("player", {}) as Dictionary).get("gold", 0))
	_merchant_heading("For sale   (you have %d gold)" % gold)
	var parsed: Variant = JSON.parse_string(session.merchant_stock_json(current_merchant_id))
	var stock: Array = parsed as Array if parsed is Array else []
	if stock.is_empty():
		_merchant_heading("Sold out.", 14)
	var pack := UiKit.parse(session.pack_json())
	var worn_by_slot := {}
	for e_v: Variant in UiKit.as_list(pack.get("equipped")):
		var ed := UiKit.as_dict(e_v)
		var wi := UiKit.as_dict(ed.get("item"))
		if not wi.is_empty():
			worn_by_slot[str(ed.get("slot", ""))] = wi
	for i: int in stock.size():
		var item: Dictionary = stock[i] as Dictionary
		var qty := _as_int(item.get("quantity", 1), 1)
		var price := _as_int(item.get("value", 0)) * maxi(1, qty)
		var stat_bit := _shop_stat_summary(item, worn_by_slot)
		var row_lbl := "%s%s (%s)%s" % [
			str(item.get("name", "?")),
			" ×%d" % qty if qty > 1 else "",
			str(item.get("rarity", "")),
			"  ·  " + stat_bit if stat_bit != "" else "",
		]
		_merchant_row(row_lbl, str(item.get("description", "")), "Buy  %dg" % price, price <= gold, _on_buy_item.bind(i))
	var forge := current_merchant_id in ["torin", "blacksmith", "halda"]
	if forge:
		_merchant_heading("Temper gear")
		for e_v: Variant in UiKit.as_list(pack.get("equipped")):
			_temper_row(UiKit.as_dict(UiKit.as_dict(e_v).get("item")), gold)
		for i_v: Variant in UiKit.as_list(pack.get("items")):
			_temper_row(UiKit.as_dict(i_v), gold)
	_merchant_heading("Sell")
	for i_v: Variant in UiKit.as_list(pack.get("items")):
		var it := UiKit.as_dict(i_v)
		if str(it["category"]) == "quest":
			continue
		var q := _as_int(it["quantity"], 1)
		_merchant_row("%s%s" % [str(it["name"]), " ×%d" % q if q > 1 else ""], str(it["description"]),
			"Sell  +%dg" % _as_int(it["sell"]), true, _merchant_act.bind("sell", str(it["id"])))


func _shop_stat_summary(item: Dictionary, worn_by_slot: Dictionary) -> String:
	var stats_v: Variant = item.get("stats")
	if not (stats_v is Dictionary):
		return ""
	var st: Dictionary = stats_v
	var slot := str(item.get("slot", "")).to_lower()
	var worn_stats := {}
	if worn_by_slot.has(slot):
		var ws_v: Variant = (worn_by_slot[slot] as Dictionary).get("stats")
		if ws_v is Dictionary:
			worn_stats = ws_v as Dictionary
	var parts: PackedStringArray = []
	var keys: Array = [
		["atk", "ATK"], ["def", "DEF"], ["spellPower", "SP"],
		["maxHp", "HP"], ["maxMana", "MP"], ["critChance", "Crit"], ["dodgeChance", "Dodge"],
	]
	var net := 0.0
	for pair_v: Variant in keys:
		var pair: Array = pair_v as Array
		var k := str(pair[0])
		var v := _as_float(st.get(k, 0.0))
		var wv := _as_float(worn_stats.get(k, 0.0))
		net += v - wv
		if absf(v) >= 0.5:
			var delta := v - wv
			var dtxt := ""
			if worn_by_slot.has(slot) and absf(delta) >= 0.5:
				dtxt = " (%s%d)" % ["+" if delta > 0.0 else "", int(roundf(delta))]
			parts.append("%s +%d%s" % [str(pair[1]), int(roundf(v)), dtxt])
	if parts.is_empty():
		return ""
	var out := " ".join(parts)
	if worn_by_slot.has(slot) and net > 0.5:
		out += " ▲"
	return out


func _temper_row(it: Dictionary, gold: int) -> void:
	if it.is_empty() or it.get("temperCost") == null:
		return
	var cost := _as_int(it["temperCost"])
	_merchant_row(str(it["name"]) + ("  (worn)" if UiKit.as_flag(it["worn"]) else ""), "Raises every stat it has. Up to +3.",
		"Temper  %dg" % cost, cost <= gold, _merchant_act.bind("temper", str(it["id"])))


func _merchant_heading(text: String, size := 16) -> void:
	merchant_rows.add_child(UiKit.label(text, size, UI_GOLD if size >= 16 else UI_INK))


func _merchant_row(text: String, tip: String, action: String, enabled: bool, pressed: Callable) -> void:
	var row := HBoxContainer.new()
	var l := make_label()
	l.text = text
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var b := make_button(action)
	b.disabled = not enabled
	b.pressed.connect(pressed)
	row.add_child(b)
	merchant_rows.add_child(row)


func _merchant_act(action: String, id: String) -> void:
	_pack_result(UiKit.parse(session.pack_action(action, id)))
	rebuild_merchant_rows()


func _on_buy_item(index: int) -> void:
	if session.buy_item(current_merchant_id, index):
		refresh() # gold/inventory changed; snapshot shows it
		rebuild_merchant_rows() # stock may have changed too


# ---------------------------------------------------------------------------
# Small helpers
# ---------------------------------------------------------------------------

static func _as_text(v: Variant, fallback: String = "") -> String:
	if v is String:
		return v
	return fallback


static func _as_int(v: Variant, fallback: int = 0) -> int:
	if v is int:
		return v
	if v is float:
		var vf: float = v
		return int(vf)
	return fallback


static func _as_float(v: Variant, fallback: float = 0.0) -> float:
	if v is float:
		return v
	if v is int:
		var vi: int = v
		return float(vi)
	return fallback


static func _as_bool(v: Variant, fallback: bool = false) -> bool:
	return v if v is bool else fallback


func clear_children(node: Node) -> void:
	for child: Node in node.get_children():
		node.remove_child(child)
		child.queue_free() # may run inside this child's own signal


func _flicker_forge(delta: float) -> void:
	if forge_lights.is_empty():
		return
	_flicker_t += delta
	for i: int in forge_lights.size():
		var l: OmniLight3D = forge_lights[i] as OmniLight3D
		if is_instance_valid(l):
			var base := _as_float(l.get_meta("base_energy", 3.0), 3.0)
			var n := sin(_flicker_t * 11.0 + float(i) * 1.7) * 0.6 + sin(_flicker_t * 23.7 + float(i) * 3.1) * 0.4
			l.light_energy = base * (0.9 + 0.1 * n)


# ---------------------------------------------------------------------------
# Presentation cues: VFX + sound for what the core says just happened
# ---------------------------------------------------------------------------

## Drain the core's fx cues (hit, kill, pickup, chest, ...) and play them.
## Called from refresh(), i.e. after every forwarded action.
func play_fx() -> void:
	var parsed: Variant = JSON.parse_string(session.take_fx_json())
	if not (parsed is Array):
		return
	juice.begin_beat()
	# Blows in one turn play one after another (player swing, companion,
	# each enemy's reply) so a multi-action turn reads; a key press flushes
	# the rest at once (flush_cues).
	var t := 0.0
	for c_var: Variant in (parsed as Array):
		var cue: Dictionary = c_var as Dictionary
		cue_queue.append({"t": t, "cue": cue})
		if ATTACK_CUES.has(str(cue.get("kind", ""))):
			t += CUE_STAGGER
	_drain_cues(0.0)


const ATTACK_CUES := ["hit", "crit", "player_hit", "companion_hit", "kill"]


func _drain_cues(delta: float) -> void:
	if cue_queue.is_empty():
		return
	for q_var: Variant in cue_queue:
		var q: Dictionary = q_var as Dictionary
		q["t"] = _as_float(q["t"]) - delta
	while not cue_queue.is_empty():
		var head: Dictionary = cue_queue[0] as Dictionary
		if _as_float(head["t"]) > 0.0:
			break
		var popped: Dictionary = cue_queue.pop_front() as Dictionary
		_play_cue(popped["cue"] as Dictionary)
	if cue_queue.is_empty():
		_settle_leftovers()


## Play everything still queued right now (input buffering).
func flush_cues() -> void:
	while not cue_queue.is_empty():
		var popped: Dictionary = cue_queue.pop_front() as Dictionary
		_play_cue(popped["cue"] as Dictionary)
	_settle_leftovers()
	juice.snap()


## Deaths and damage the cues didn't claim (DoT ticks, thorns...).
func _settle_leftovers() -> void:
	for tk_var: Variant in dying.keys():
		juice.die(dying[tk_var] as Node3D)
	dying.clear()
	for tk_var: Variant in pending_numbers.keys():
		var tk: String = str(tk_var)
		var parts: PackedStringArray = tk.split(",")
		_float_damage("", _as_int(parts[0]), _as_int(parts[1]), _as_int(pending_numbers[tk_var]))
	pending_numbers.clear()


## Lunge / flash / number / hit-stop / shake for one cue, then its VFX + SFX.
func _cue_juice(kind: String, x: int, y: int, dx: int, dy: int, amount: int) -> void:
	var tk := "%d,%d" % [x, y]
	var target := actor_at(x, y)
	var dir := Vector3(float(dx), 0.0, float(dy))
	match kind:
		"hit", "crit", "companion_hit", "player_hit":
			if maxi(absi(dx), absi(dy)) == 1:
				var attacker := actor_at(x - dx, y - dy)
				face_actor(attacker, dir)
				juice.lunge(attacker, dir)
			elif dir.length() > 0.0 and player_node != null:
				face_actor(player_node, dir)
				juice.lunge(player_node, dir) # ranged: a cast pose
			if target != null:
				juice.flash(target, Color(1.0, 0.45, 0.4) if kind == "player_hit" else Color.WHITE)
		"ember_lance", "venom_tip", "executioners_mark", "shield_bash", "frost_nova":
			if player_node != null and dir.length() > 0.0:
				juice.lunge(player_node, dir)
			if target != null:
				juice.flash(target)
		"kill":
			if dying.has(tk):
				juice.die(dying[tk] as Node3D)
				dying.erase(tk)
		"deathless", "spore_burst":
			if target != null:
				juice.flash(target, Color(0.7, 1.0, 0.5))
	# A cue's rolled amount is the number the log just printed. HP lost is only
	# the fallback (thorns, a tick with no cue). Subtracting keeps a second
	# blow on the same tile from being swallowed by the first.
	if kind != "windup":
		var rolled := amount
		if rolled > 0:
			if pending_numbers.has(tk):
				var left := _as_int(pending_numbers[tk]) - rolled
				if left > 0:
					pending_numbers[tk] = left
				else:
					pending_numbers.erase(tk)
			_float_damage(kind, x, y, rolled)
		elif pending_numbers.has(tk):
			var dmg := _as_int(pending_numbers[tk])
			pending_numbers.erase(tk)
			_float_damage(kind, x, y, dmg)
	match kind:
		"crit":
			juice.hit_stop(0.06)
			juice.add_trauma(0.3)
		"kill":
			juice.hit_stop(0.07)
			juice.add_trauma(0.28)
		"player_hit":
			juice.hit_stop(0.05)
			juice.add_trauma(0.42)
		"spore_burst", "frost_nova":
			juice.add_trauma(0.5)
		"boss_roar":
			juice.add_trauma(0.6)


func _float_damage(kind: String, x: int, y: int, dmg: int) -> void:
	var col := Color(1.0, 0.94, 0.78)
	if kind == "player_hit":
		col = Color(1.0, 0.36, 0.3)
	elif kind == "companion_hit":
		col = Color(0.45, 0.92, 0.84)
	elif kind == "crit":
		col = Color(1.0, 0.85, 0.25)
	elif kind == "":
		col = Color(0.85, 0.75, 1.0)
	# Feet, not the tile plane: a figure in the sinkhole is not at y = 0,
	# and the bar is a child of the figure.
	var feet := 0.0
	var who := actor_at(x, y)
	if who != null:
		feet = who.position.y
	juice.number(fx_root, Vector3(float(x), feet, float(y)), str(dmg) + ("!" if kind == "crit" else ""), col, kind == "crit")


func _play_cue(cue: Dictionary) -> void:
	var kind := str(cue.get("kind", ""))
	var cx := _as_int(cue.get("x", 0))
	var cy := _as_int(cue.get("y", 0))
	var cdx := _as_int(cue.get("dx", 0))
	var cdy := _as_int(cue.get("dy", 0))
	_cue_juice(kind, cx, cy, cdx, cdy, _as_int(cue.get("amount", 0)))
	var elev := OakhavenDiorama.tile_elevation(current_zone_id, cx, cy)
	var at := Vector3(float(cx), elev + 0.6, float(cy))
	var dir := Vector3(float(cdx), 0.0, float(cdy))
	match kind:
		"hit", "crit":
			# The slash is authored at character scale, swinging along -Z
			# from the attacker's origin: spawn it on the attacker's tile,
			# facing the target, shrunk to the 1-unit tile grid.
			if dir.length() > 0.0:
				var from := Vector3(at.x - dir.x, elev, at.z - dir.z)
				var swing := VFXEffect.spawn(VFX_SLASH, fx_root, from, Basis.looking_at(dir.normalized(), Vector3.UP))
				swing.scale = Vector3.ONE * SLASH_SCALE
			# The spark is authored at about two tiles across. Keep a hit on the
			# target so the miniature stays readable.
			spawn_vfx(VFX_HIT, at, 0.72 if kind == "crit" else 0.48)
		"kill":
			spawn_vfx(VFX_HIT, at, 0.85)
		"player_hit":
			spawn_vfx(VFX_HIT, at, 0.42)
		"unseal":
			spawn_vfx(VFX_HIT, at + Vector3(0, 0.6, 0), 2.0)
		"shield_bash":
			spawn_vfx(VFX_HIT, at, 1.4)
		"frost_nova":
			spawn_vfx(VFX_HIT, at, 3.0)
		"iron_fortress", "shadowstep":
			spawn_sparkle(at, 1.6)
		"ember_lance", "venom_tip", "executioners_mark":
			spawn_vfx(VFX_HIT, at, 1.2)
		"pickup", "chest", "brazier", "waystone":
			spawn_sparkle(at, 1.0)
		"level_up":
			spawn_sparkle(at, 1.6)
		"heal", "mana":
			spawn_sparkle(at, 1.2)
		"town_build":
			spawn_vfx(VFX_HIT, at + Vector3(0.0, 0.5, 0.0), 2.4)
			spawn_sparkle(at, 2.0)
			spawn_sparkle(at + Vector3(-0.9, 0.3, 0.4), 1.5)
			spawn_sparkle(at + Vector3(0.9, 0.3, -0.4), 1.5)
		"town_relocate":
			spawn_sparkle(at, 1.8)
		"town_tier_up":
			spawn_sparkle(at, 2.2)
		"companion", "haste":
			spawn_sparkle(at, 1.0)
		"companion_hit":
			if dir.length() > 0.0:
				var from := Vector3(at.x - dir.x, 0.0, at.z - dir.z)
				var swing := VFXEffect.spawn(VFX_SLASH, fx_root, from, Basis.looking_at(dir.normalized(), Vector3.UP))
				swing.scale = Vector3.ONE * (SLASH_SCALE * 0.8)
			spawn_vfx(VFX_HIT, at, 0.85)
		"deathless", "boss_roar":
			spawn_vfx(VFX_HIT, at + Vector3(0.0, 0.5, 0.0), 2.0)
			spawn_sparkle(at, 1.4)
		"spore_burst":
			spawn_vfx(VFX_HIT, at, 2.2)
	play_sfx(kind)


func spawn_vfx(scene: PackedScene, at: Vector3, scale: float) -> void:
	var fx := VFXEffect.spawn(scene, fx_root, at)
	fx.scale = Vector3.ONE * scale


## pickup_sparkle loops until stopped; stop() lets live particles finish
## and then frees the node (auto_free).
func spawn_sparkle(at: Vector3, scale: float) -> void:
	var fx := VFXEffect.spawn(VFX_SPARKLE, fx_root, at)
	fx.scale = Vector3.ONE * scale
	get_tree().create_timer(SPARKLE_SECONDS).timeout.connect(func() -> void:
		if is_instance_valid(fx):
			fx.stop())


func play_sfx(kind: String) -> void:
	var stream := sfx_stream(kind)
	if stream == null:
		return
	if kind in UI_BUS_CUES and ui_audio != null:
		ui_audio.stream = stream
		ui_audio.volume_db = 0.0
		ui_audio.pitch_scale = 1.0
		ui_audio.play()
		return
	var ap: AudioStreamPlayer = sfx_players[sfx_next] as AudioStreamPlayer
	sfx_next = (sfx_next + 1) % sfx_players.size()
	ap.stream = stream
	ap.volume_db = 0.0
	ap.pitch_scale = randf_range(0.94, 1.06)
	ap.play()


## Footstep on a successful move (a random one of four, slightly quieter).
func play_step() -> void:
	var path: String = STEP_SFX[randi() % STEP_SFX.size()]
	if not sfx_cache.has(path):
		sfx_cache[path] = load(path) if ResourceLoader.exists(path) else null
	if sfx_cache[path] == null:
		return
	var ap: AudioStreamPlayer = sfx_players[sfx_next] as AudioStreamPlayer
	sfx_next = (sfx_next + 1) % sfx_players.size()
	ap.stream = sfx_cache[path] as AudioStream
	ap.volume_db = -8.0
	ap.pitch_scale = randf_range(0.93, 1.07)
	ap.play()


func sfx_stream(kind: String) -> AudioStream:
	for path_var: Variant in (SFX.get(kind, []) as Array):
		var path: String = str(path_var)
		if not sfx_cache.has(path):
			sfx_cache[path] = load(path) if ResourceLoader.exists(path) else null
		if sfx_cache[path] != null:
			return sfx_cache[path] as AudioStream
	return null


# ---------------------------------------------------------------------------
# Skills: hotbar, aiming, telegraphs, skills panel (rules in combat_turn.rs)
# ---------------------------------------------------------------------------

func is_aiming() -> bool:
	return state.get("armedSkill") != null


## Forward one session call that returns a bridge event, then repaint.
func do_session_action(call: Callable) -> void:
	var ev: String = str(call.call())
	handle_event(ev)
	refresh()


func update_hotbar() -> void:
	var sig := "%s%s" % [JSON.stringify(state.get("hotbar", [])), state.get("armedSkill")]
	if sig == _last_hotbar:
		return
	_last_hotbar = sig
	clear_children(hotbar_box)
	var armed: Variant = state.get("armedSkill")
	var slots: Array = state.get("hotbar", []) as Array
	for i: int in slots.size():
		var slot: Variant = slots[i]
		var b := make_button("")
		b.custom_minimum_size = Vector2(88, 48)
		b.add_theme_font_size_override("font_size", 11)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.clip_text = true
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		if slot == null:
			b.text = str(i + 1)
			b.disabled = true
			b.custom_minimum_size = Vector2(40, 48)
			b.modulate = Color(1, 1, 1, 0.45)
		else:
			var sk: Dictionary = slot as Dictionary
			var cd := _as_int(sk.get("cooldown", 0))
			var tail := "%d · %d MP" % [i + 1, _as_int(sk.get("manaCost", 0))]
			if cd > 0:
				tail = "%d · cd %dt" % [i + 1, cd]
			b.text = "%s\n%s" % [str(sk.get("name", "")), tail]
			b.tooltip_text = "%s · rank %d · range %d" % [str(sk.get("name", "")), _as_int(sk.get("rank", 0)), _as_int(sk.get("range", 0))]
			if not _as_bool(sk.get("ready", false)):
				b.modulate = Color(0.6, 0.6, 0.65)
			if armed != null and str(armed) == str(sk.get("id", "")):
				b.modulate = Color(1.0, 0.9, 0.4)
			b.pressed.connect(func() -> void:
				do_session_action(func() -> String: return session.trigger_hotbar(i)))
		hotbar_box.add_child(b)
	# Hug the slots against the right edge instead of a fixed wide tray.
	hotbar_panel.offset_left = hotbar_panel.offset_right - hotbar_panel.get_combined_minimum_size().x


## Aim cursor on the aimed tile; red tiles where telegraphed enemy attacks
## will land next turn.
func update_combat_overlays() -> void:
	var zone: Dictionary = state["zone"]
	var zid := str(zone["id"])
	var aim_var: Variant = state.get("aimedTarget")
	aim_marker.visible = is_aiming() and aim_var is Dictionary
	if aim_marker.visible:
		var aim: Dictionary = aim_var as Dictionary
		var ax := _as_int(aim["x"])
		var ay := _as_int(aim["y"])
		aim_marker.position = Vector3(float(ax), OakhavenDiorama.tile_elevation(zid, ax, ay) + 0.04, float(ay))
	var used_marks := 0
	for e_var: Variant in (zone.get("enemies", []) as Array):
		var e: Dictionary = e_var as Dictionary
		if not _as_bool(e.get("visible", true), true):
			continue
		var intent_var: Variant = e.get("intent")
		if not (intent_var is Dictionary):
			continue
		var intent: Dictionary = intent_var as Dictionary
		for t_var: Variant in (intent.get("targetTiles", []) as Array):
			var t: Dictionary = t_var as Dictionary
			if used_marks == _telegraph_pool.size():
				var made := make_tile_marker(Color(0.95, 0.15, 0.1, 0.45), 0.03)
				telegraph_root.add_child(made)
				_telegraph_pool.append(made)
			var m := _telegraph_pool[used_marks]
			used_marks += 1
			var tx := _as_int(t["x"])
			var ty := _as_int(t["y"])
			m.position = Vector3(float(tx), OakhavenDiorama.tile_elevation(zid, tx, ty) + 0.02, float(ty))
			m.show()
	for i: int in range(used_marks, _telegraph_pool.size()):
		_telegraph_pool[i].hide()


func make_tile_marker(color: Color, height: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.92, height, 0.92)
	mi.mesh = box
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = color
	mi.material_override = mat
	return mi


func toggle_skills_panel() -> void:
	if skills_panel.visible:
		skills_panel.hide()
		_sync_chrome()
	else:
		rebuild_skills_panel()
		skills_panel.show()
		_sync_chrome()
		UiKit.focus_first(skills_box)


func rebuild_skills_panel() -> void:
	clear_children(skills_box)
	var parsed: Variant = JSON.parse_string(session.skills_json())
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed as Dictionary
	var head := make_label()
	head.add_theme_font_size_override("font_size", 17)
	head.text = "Skills — %d point(s) to spend   (assign learned actives to hotbar 1–5)" % _as_int(data.get("skillPoints", 0))
	skills_box.add_child(head)
	var branch := ""
	for sk_v: Variant in (data.get("skills", []) as Array):
		var sk: Dictionary = sk_v as Dictionary
		if str(sk["branch"]) != branch:
			branch = str(sk["branch"])
			var bl := make_label()
			bl.add_theme_font_size_override("font_size", 15)
			bl.add_theme_color_override("font_color", Color(1.0, 0.82, 0.45))
			bl.text = branch.capitalize()
			skills_box.add_child(bl)
		var card := VBoxContainer.new()
		card.add_theme_constant_override("separation", 3)
		var row := HBoxContainer.new()
		var l := make_label()
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.custom_minimum_size = Vector2(460, 0)
		var is_passive := str(sk["kind"]) == "passive"
		var rng_n := _as_int(sk.get("range", 0))
		var kind := "passive" if is_passive else "%d MP · cd %dt%s" % [_as_int(sk["manaCost"]), _as_int(sk["cooldown"]), " · rng %d" % rng_n if rng_n > 0 else ""]
		var desc := str(sk["summary"])
		if sk.get("scalingNote") != null and str(sk["scalingNote"]) != "":
			desc += "  [" + str(sk["scalingNote"]) + "]"
		if sk.get("next") != null:
			desc += "\nNext: " + str(sk["next"])
		if not _as_bool(sk.get("canLearn", false)) and sk.get("reason") != null:
			desc += "\n(" + str(sk["reason"]) + ")"
		var rank := _as_int(sk["rank"])
		l.text = "%s %s  (tier %d, rank %d/3, %s)\n%s" % [str(sk["glyph"]), str(sk["name"]), _as_int(sk["tier"]), rank, kind, desc]
		row.add_child(l)
		var b := make_button("Learn")
		b.disabled = not _as_bool(sk.get("canLearn", false))
		if sk.get("reason") != null:
			b.tooltip_text = str(sk["reason"])
		var sid := str(sk["id"])
		b.pressed.connect(func() -> void:
			if session.learn_skill(sid):
				refresh()
				rebuild_skills_panel())
		row.add_child(b)
		card.add_child(row)
		if rank > 0 and not is_passive:
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 4)
			var hl := make_label()
			hl.add_theme_font_size_override("font_size", 12)
			hl.add_theme_color_override("font_color", Color(0.76, 0.69, 0.56))
			hl.text = "Hotbar:"
			hb.add_child(hl)
			var cur_slot := _as_int(sk.get("hotbarSlot", -1), -1) if sk.get("hotbarSlot") != null else -1
			for slot_i: int in 5:
				var sb := make_button("[%d]" % (slot_i + 1))
				sb.add_theme_font_size_override("font_size", 11)
				if cur_slot == slot_i:
					sb.modulate = Color(1.0, 0.90, 0.45)
				sb.pressed.connect(func() -> void:
					_pack_result(UiKit.parse(session.pack_action("hotbar", "%s:%d" % [sid, slot_i])))
					rebuild_skills_panel())
				hb.add_child(sb)
			card.add_child(hb)
		skills_box.add_child(card)


# ---------------------------------------------------------------------------
# Save / continue (slots 1-3; rules + format in session_save.rs)
# ---------------------------------------------------------------------------

func save_dir() -> String:
	if save_dir_override != "":
		return save_dir_override
	return OS.get_user_data_dir().path_join("saves")


func autosave() -> void:
	if not saving_enabled or title_screen != null:
		return # nothing to save before the player picks Continue / New Game
	actions_since_save = 0
	if not session.save_game(save_dir(), active_slot):
		push_warning("ElfStory: autosave failed (%s)" % save_dir())


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		autosave()


## On launch: the full-screen title (title_screen.gd) over the idle town.
## Picking New Adventure or Continue hands the game over and closes it.
func show_title() -> void:
	title_screen = TitleScreen.new() as TitleScreen
	title_screen.setup(session, save_dir())
	title_screen.start_new.connect(_on_title_start_new)
	title_screen.continue_slot.connect(_on_title_continue)
	title_screen.ui_click.connect(play_sfx.bind("ui_click"))
	var layer := CanvasLayer.new()
	layer.name = "Title"
	layer.layer = 10 # above the HUD
	layer.add_child(title_screen)
	add_child(layer)


func _on_title_start_new(slot: int, starter_class: String, difficulty: String) -> void:
	var seed := int(Time.get_unix_time_from_system()) & 0x7fffffff
	session.new_game_with_difficulty("Garth", starter_class, seed, difficulty)
	active_slot = slot
	close_title()
	reset_view()
	autosave() # the slot shows the new adventure straight away


func _on_title_continue(slot: int) -> void:
	var res: String = session.load_game(save_dir(), slot)
	if res != "ok":
		title_screen.show_slot_error(slot, res)
		return
	active_slot = slot
	close_title()
	reset_view()


## A different game is now in the session: rebuild everything for it.
func reset_view() -> void:
	current_zone_id = ""
	current_build_key = ""
	terrain_zone = ""
	terrain_rev = -1
	auto_kind = ""
	_last_hotbar = ""
	_last_quests = ""
	camera_snapped = false
	actions_since_save = 0
	refresh()


func close_title() -> void:
	if title_screen != null:
		title_screen.get_parent().queue_free() # its CanvasLayer
		title_screen = null

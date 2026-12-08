extends RefCounted
## Dungeon atmosphere: dark ambient so the torch pool does the work, warm
## flickering torch posts, a low mist that lights up around flames, and dust
## drifting through the player's light. Presentation only.
##
## Each floor maps to a theme (theme_for) with its own palette, flame colour,
## mist and motes. Themes in LIT_THEMES get it.
##
## Budget: one shadowed omni (the player's torch) plus the sun; torch-post
## lights never cast shadows. Torch posts are hidden until their tile is seen,
## so no flame gives away an unexplored room.

# Every floor theme gets the dungeon_1 treatment with its own palette.
# dungeon_1 (Reliquary) is the approved look (Dec 3/4); the rest are the
# first pass from Dec 5 and wait for Garth's yes. Drop a theme from
# LIT_THEMES to put its floors back on the old flat look.
const LIT_THEMES := ["reliquary", "ossuary", "ember", "crucible", "obsidian", "abyss", "barrow", "hollow", "frostpeak", "caldera"]

const POST_HEIGHT := 2.4 # tall box from y = -1, so the post top sits at 1.4
const POST_WIDTH := 0.26

## One entry per floor theme. Reliquary holds the shipped dungeon_1 values;
## the others start from it and change only what the theme needs.
##   floor/wall/cap: tile colours (hue; the stone texture gives the value)
##   flame/flame_core: torch-post light and flame mesh colours
##   sun/sun_e: faint fill from far above; amb/amb_e: ambient light
##   bg: void colour; fog: depth-fog colour; fog_d: depth-fog density
##   mist/mist_d: low FogVolume albedo and density
##   dust/dust_up: mote colour and upward drift (negative falls, like snow)
##   rough: stone roughness multiplier (obsidian and ice are glossy)
const THEMES := {
	# Moss-Sunken Reliquary: warm grey stone with a little green in it.
	"reliquary": {
		"floor": Color(0.33, 0.33, 0.30), "wall": Color(0.34, 0.35, 0.32), "cap": Color(0.10, 0.10, 0.11),
		"flame": Color(1.0, 0.62, 0.32), "flame_core": Color(1.0, 0.78, 0.42),
		"sun": Color(0.55, 0.64, 0.88), "sun_e": 0.12, "amb": Color(0.30, 0.32, 0.38), "amb_e": 0.14,
		"bg": Color(0.010, 0.010, 0.014), "fog": Color(0.05, 0.05, 0.06), "fog_d": 0.003,
		"mist": Color(0.80, 0.82, 0.74), "mist_d": 0.08,
		"dust": Color(1.0, 0.82, 0.58, 0.4), "dust_up": 0.015, "rough": 1.0,
	},
	# Frost-Bound Ossuary: cold bone-grey stone, rime-white mist, blue fill.
	"ossuary": {
		"floor": Color(0.31, 0.33, 0.36), "wall": Color(0.36, 0.38, 0.42), "cap": Color(0.09, 0.10, 0.13),
		"flame": Color(1.0, 0.66, 0.40), "flame_core": Color(1.0, 0.84, 0.56),
		"sun": Color(0.56, 0.70, 0.98), "sun_e": 0.16, "amb": Color(0.30, 0.38, 0.52), "amb_e": 0.18,
		"bg": Color(0.010, 0.013, 0.022), "fog": Color(0.05, 0.07, 0.10), "fog_d": 0.004,
		"mist": Color(0.82, 0.88, 0.96), "mist_d": 0.11,
		"dust": Color(0.82, 0.90, 1.0, 0.45), "dust_up": -0.02, "rough": 0.85,
	},
	# The Ember Vaults: near-black basalt, red haze, sparks rising.
	"ember": {
		"floor": Color(0.25, 0.22, 0.21), "wall": Color(0.24, 0.21, 0.21), "cap": Color(0.07, 0.05, 0.05),
		"flame": Color(1.0, 0.48, 0.20), "flame_core": Color(1.0, 0.66, 0.30),
		"sun": Color(0.92, 0.42, 0.24), "sun_e": 0.10, "amb": Color(0.40, 0.22, 0.16), "amb_e": 0.15,
		"bg": Color(0.018, 0.008, 0.006), "fog": Color(0.09, 0.03, 0.02), "fog_d": 0.004,
		"mist": Color(0.86, 0.52, 0.36), "mist_d": 0.07,
		"dust": Color(1.0, 0.52, 0.20, 0.7), "dust_up": 0.08, "rough": 0.95,
	},
	# Inquisitor Crucible: sandy brass-tinted ashlar, smoky amber, a violet rune glow.
	"crucible": {
		"floor": Color(0.36, 0.32, 0.27), "wall": Color(0.37, 0.33, 0.28), "cap": Color(0.10, 0.08, 0.07),
		"flame": Color(1.0, 0.70, 0.34), "flame_core": Color(1.0, 0.86, 0.50),
		"sun": Color(0.62, 0.50, 0.92), "sun_e": 0.12, "amb": Color(0.36, 0.30, 0.40), "amb_e": 0.15,
		"bg": Color(0.014, 0.011, 0.012), "fog": Color(0.07, 0.05, 0.05), "fog_d": 0.0035,
		"mist": Color(0.78, 0.70, 0.58), "mist_d": 0.09,
		"dust": Color(1.0, 0.80, 0.48, 0.45), "dust_up": 0.03, "rough": 0.9,
	},
	# The Obsidian Sanctum: glossy black-violet stone, cold violet light.
	"obsidian": {
		"floor": Color(0.22, 0.20, 0.25), "wall": Color(0.23, 0.21, 0.27), "cap": Color(0.05, 0.04, 0.07),
		"flame": Color(0.74, 0.50, 1.0), "flame_core": Color(0.88, 0.74, 1.0),
		"sun": Color(0.60, 0.50, 0.95), "sun_e": 0.12, "amb": Color(0.30, 0.24, 0.44), "amb_e": 0.16,
		"bg": Color(0.010, 0.006, 0.016), "fog": Color(0.05, 0.03, 0.08), "fog_d": 0.003,
		"mist": Color(0.70, 0.62, 0.86), "mist_d": 0.06,
		"dust": Color(0.82, 0.66, 1.0, 0.45), "dust_up": 0.01, "rough": 0.55,
	},
	# The Endless Abyss: blue-black, barely lit, spectral teal flames.
	"abyss": {
		"floor": Color(0.21, 0.23, 0.26), "wall": Color(0.22, 0.24, 0.28), "cap": Color(0.04, 0.05, 0.07),
		"flame": Color(0.40, 0.88, 0.92), "flame_core": Color(0.70, 0.98, 1.0),
		"sun": Color(0.40, 0.55, 0.85), "sun_e": 0.08, "amb": Color(0.20, 0.26, 0.38), "amb_e": 0.11,
		"bg": Color(0.004, 0.006, 0.012), "fog": Color(0.02, 0.03, 0.06), "fog_d": 0.005,
		"mist": Color(0.58, 0.72, 0.86), "mist_d": 0.09,
		"dust": Color(0.60, 0.90, 1.0, 0.4), "dust_up": 0.01, "rough": 0.9,
	},
	# Whispering Barrow: earthen brown-grey, pale ghost-green flames.
	"barrow": {
		"floor": Color(0.34, 0.31, 0.27), "wall": Color(0.33, 0.30, 0.27), "cap": Color(0.09, 0.08, 0.07),
		"flame": Color(0.62, 0.95, 0.66), "flame_core": Color(0.84, 1.0, 0.84),
		"sun": Color(0.62, 0.66, 0.70), "sun_e": 0.10, "amb": Color(0.32, 0.32, 0.34), "amb_e": 0.13,
		"bg": Color(0.010, 0.010, 0.010), "fog": Color(0.05, 0.05, 0.05), "fog_d": 0.004,
		"mist": Color(0.78, 0.84, 0.76), "mist_d": 0.12,
		"dust": Color(0.80, 0.96, 0.82, 0.35), "dust_up": 0.0, "rough": 1.0,
	},
	# Fungal Hollow: dark teal-green stone, glowing spores drifting.
	"hollow": {
		"floor": Color(0.26, 0.31, 0.28), "wall": Color(0.25, 0.30, 0.28), "cap": Color(0.05, 0.08, 0.07),
		"flame": Color(1.0, 0.64, 0.34), "flame_core": Color(1.0, 0.80, 0.46),
		"sun": Color(0.40, 0.90, 0.72), "sun_e": 0.12, "amb": Color(0.20, 0.40, 0.36), "amb_e": 0.17,
		"bg": Color(0.005, 0.014, 0.012), "fog": Color(0.03, 0.08, 0.06), "fog_d": 0.005,
		"mist": Color(0.58, 0.90, 0.74), "mist_d": 0.12,
		"dust": Color(0.56, 1.0, 0.76, 0.7), "dust_up": 0.02, "rough": 0.8,
	},
	# Frostpeak Cavern: pale blue ice-stone, brighter cold fill, snow falling.
	"frostpeak": {
		"floor": Color(0.36, 0.40, 0.45), "wall": Color(0.40, 0.45, 0.52), "cap": Color(0.10, 0.12, 0.16),
		"flame": Color(1.0, 0.68, 0.42), "flame_core": Color(1.0, 0.86, 0.58),
		"sun": Color(0.66, 0.80, 1.0), "sun_e": 0.22, "amb": Color(0.36, 0.46, 0.62), "amb_e": 0.22,
		"bg": Color(0.012, 0.018, 0.030), "fog": Color(0.07, 0.10, 0.14), "fog_d": 0.004,
		"mist": Color(0.86, 0.92, 1.0), "mist_d": 0.13,
		"dust": Color(0.92, 0.96, 1.0, 0.6), "dust_up": -0.05, "rough": 0.6,
	},
	# Ashen Caldera: Ember Vaults with grey ash falling instead of sparks rising.
	"caldera": {
		"floor": Color(0.27, 0.24, 0.22), "wall": Color(0.26, 0.23, 0.22), "cap": Color(0.07, 0.05, 0.05),
		"flame": Color(1.0, 0.50, 0.22), "flame_core": Color(1.0, 0.68, 0.32),
		"sun": Color(0.95, 0.46, 0.26), "sun_e": 0.12, "amb": Color(0.40, 0.24, 0.18), "amb_e": 0.15,
		"bg": Color(0.018, 0.009, 0.007), "fog": Color(0.09, 0.04, 0.03), "fog_d": 0.0045,
		"mist": Color(0.70, 0.60, 0.56), "mist_d": 0.08,
		"dust": Color(0.72, 0.68, 0.66, 0.5), "dust_up": -0.03, "rough": 0.95,
	},
}

var root: Node3D
var dust: GPUParticles3D
var mist: FogVolume
var torches: Array = [] # [Vector2i tile, Node3D post top, OmniLight3D]
var active := false
var _t := 0.0
var _saved := {}


var theme: Dictionary = {}


## Floor theme by zone id: the main descent by depth (world.rs
## generate_dungeon_floor_impl names), the side branches by branch and floor
## (world.rs side_floor_meta). "" for anything that isn't a dungeon floor.
static func theme_for(zone_id: String) -> String:
	var parts := zone_id.split("_")
	if parts.size() != 2 or not parts[1].is_valid_int():
		return ""
	var n := parts[1].to_int()
	if n < 1:
		return ""
	match parts[0]:
		"dungeon":
			const MAIN: Array[String] = ["reliquary", "ossuary", "ember", "crucible", "obsidian"]
			return MAIN[n - 1] if n <= MAIN.size() else "abyss"
		"barrow":
			return "barrow"
		"mire":
			return "hollow"
		"frost":
			return "caldera" if n >= 3 else "frostpeak"
	return ""


static func applies(zone_id: String) -> bool:
	return theme_for(zone_id) in LIT_THEMES


## Palette entry for a lit floor (Reliquary for anything else).
static func look(zone_id: String) -> Dictionary:
	return THEMES.get(theme_for(zone_id), THEMES["reliquary"]) as Dictionary


static func floor_color(zone_id: String) -> Color:
	return look(zone_id)["floor"] as Color


static func wall_color(zone_id: String) -> Color:
	return look(zone_id)["wall"] as Color


static func cap_tint(zone_id: String) -> Color:
	return look(zone_id)["cap"] as Color


## Stone textures for the terrain material: wall set on the tall MultiMesh,
## floor set on the flat one. Each theme names a stone set in STONE_SETS;
## a theme with no entry, or whose files are missing, uses the dungeon_1 set
## (docs/asset-gate/dungeon1-stone-2026-12-03/). The shader takes value from
## the texture and hue from the theme palette, so a set only has to carry the
## stone's shape and light/dark; "gain" rescales it to the palette.
## Plan: docs/dungeon-visuals/PLAN-other-floors-2026-12-05.md (own stone per theme).
const STONE_SETS := {
	"reliquary": {"dir": "dungeon_1", "prefix": "d1", "gain": 2.0},
	# Own stone, approved by Garth Dec 8: docs/asset-gate/basalt-ice-stone-2026-12-08/.
	# "wall_gain"/"floor_gain" override "gain" for one surface: the basalt walls read too dark and flat at 2.0, the ice floor a little washed out.
	"ember": {"dir": "basalt", "prefix": "basalt", "gain": 2.0, "wall_gain": 2.9},
	"caldera": {"dir": "basalt", "prefix": "basalt", "gain": 2.0, "wall_gain": 2.9},
	"frostpeak": {"dir": "ice", "prefix": "ice", "gain": 2.0, "floor_gain": 1.85},
	"ossuary": {"dir": "ice", "prefix": "ice", "gain": 2.0, "floor_gain": 1.85},
}


static func stone_set(zone_id: String) -> Dictionary:
	var key := theme_for(zone_id)
	var set_info: Dictionary = STONE_SETS.get(key, STONE_SETS["reliquary"])
	if stone_maps(true, set_info).is_empty() or stone_maps(false, set_info).is_empty():
		set_info = STONE_SETS["reliquary"]
	return set_info


static func apply_stone(mat: ShaderMaterial, tall: bool, zone_id: String = "dungeon_1") -> void:
	var set_info := stone_set(zone_id)
	var maps := stone_maps(tall, set_info)
	if maps.is_empty():
		return
	mat.set_shader_parameter("stone_on", 1.0)
	mat.set_shader_parameter("stone_albedo", maps[0])
	mat.set_shader_parameter("stone_normal", maps[1])
	mat.set_shader_parameter("stone_rough", maps[2])
	mat.set_shader_parameter("stone_scale", 0.3 if tall else 0.2)
	mat.set_shader_parameter("stone_gain", set_info.get("wall_gain" if tall else "floor_gain", set_info["gain"]) as float)
	mat.set_shader_parameter("stone_normal_depth", 0.55)
	mat.set_shader_parameter("stone_rough_mul", look(zone_id)["rough"] as float)


# Stone maps stay loaded once used. Without this they were freed with the
# terrain on every zone change and decoded and uploaded again (six 1024px
# WebPs with mipmaps) on the next dungeon entry: part of the entry hitch.
# A missing set is cached as [] so it is only looked up once.
static var _stone := {}


## [albedo, normal, roughness] for a set's wall or floor maps, [] if missing.
## Defaults to the dungeon_1 set.
static func stone_maps(tall: bool, set_info: Dictionary = {}) -> Array:
	if set_info.is_empty():
		set_info = STONE_SETS["reliquary"]
	var set_name := "%s_%s" % [set_info["prefix"], "wall" if tall else "floor"]
	if not _stone.has(set_name):
		var dir := "res://assets/textures/%s/" % set_info["dir"]
		var path := dir + set_name + "_albedo.webp"
		var alb: Texture2D = load(path) as Texture2D if ResourceLoader.exists(path) else null
		_stone[set_name] = [] if alb == null else [alb,
			load(dir + set_name + "_normal.webp") as Texture2D,
			load(dir + set_name + "_roughness.webp") as Texture2D]
	return _stone[set_name] as Array


func setup(parent: Node3D) -> void:
	root = Node3D.new()
	root.name = "DungeonLook"
	parent.add_child(root)
	dust = _make_dust()
	dust.emitting = false
	dust.visible = false
	parent.add_child(dust)


## Called from apply_zone_mood after the mood table has run.
func apply_env(zone_id: String, env: Environment, sun: DirectionalLight3D, torch: OmniLight3D) -> void:
	if _saved.is_empty():
		_saved = {
			"vol": env.volumetric_fog_enabled,
			"glow_i": env.glow_intensity,
			"glow_b": env.glow_bloom,
			"glow_t": env.glow_hdr_threshold,
			"ssao_i": env.ssao_intensity,
			"exposure": env.tonemap_exposure,
			"t_color": torch.light_color,
			"t_range": torch.omni_range,
			"t_att": torch.omni_attenuation,
			"t_shadow": torch.shadow_enabled,
			"sun_shadow": sun.shadow_enabled,
			"t_shadow_mode": torch.omni_shadow_mode,
		}
	active = applies(zone_id)
	theme = look(zone_id)
	dust.visible = active
	dust.emitting = active
	if not active:
		env.volumetric_fog_enabled = _saved["vol"] as bool
		env.glow_intensity = _saved["glow_i"] as float
		env.glow_bloom = _saved["glow_b"] as float
		env.glow_hdr_threshold = _saved["glow_t"] as float
		env.ssao_intensity = _saved["ssao_i"] as float
		env.tonemap_exposure = _saved["exposure"] as float
		torch.light_color = _saved["t_color"] as Color
		torch.omni_range = _saved["t_range"] as float
		torch.omni_attenuation = _saved["t_att"] as float
		torch.shadow_enabled = _saved["t_shadow"] as bool
		sun.shadow_enabled = _saved["sun_shadow"] as bool
		torch.omni_shadow_mode = _saved["t_shadow_mode"] as OmniLight3D.ShadowMode
		return
	# Faint cool fill from the breach far above; the torches carry the scene.
	var th := theme
	sun.light_color = th["sun"] as Color
	sun.light_energy = th["sun_e"] as float
	# Too dim to cast a visible shadow; its two passes go to the torch instead.
	sun.shadow_enabled = false
	env.ambient_light_color = th["amb"] as Color
	env.ambient_light_energy = th["amb_e"] as float
	env.background_color = th["bg"] as Color
	env.fog_light_color = th["fog"] as Color
	env.fog_density = th["fog_d"] as float
	env.tonemap_exposure = 1.18
	env.ssao_intensity = 3.0
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	# Volumetric fog only lives inside the mist volume (density 0 elsewhere).
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = (th["mist"] as Color).darkened(0.04)
	env.volumetric_fog_length = 64.0
	env.volumetric_fog_detail_spread = 2.0
	env.volumetric_fog_ambient_inject = 0.35
	env.volumetric_fog_anisotropy = 0.3
	env.volumetric_fog_sky_affect = 0.0
	torch.light_color = Color(1.0, 0.74, 0.48)
	torch.omni_range = 10.0
	torch.omni_attenuation = 1.1
	torch.shadow_enabled = true
	# Two shadow passes, not six: the budget is ~0.2M triangles a frame.
	torch.omni_shadow_mode = OmniLight3D.SHADOW_DUAL_PARABOLOID
	torch.shadow_blur = 1.2
	torch.light_volumetric_fog_energy = 1.4
	var dm := (dust.draw_pass_1 as QuadMesh).material as StandardMaterial3D
	dm.albedo_color = th["dust"] as Color
	(dust.process_material as ParticleProcessMaterial).gravity = Vector3(0, th["dust_up"] as float, 0)


## Torch posts and the mist volume for the current floor. Called from
## rebuild_world after the terrain is built.
func build(tiles: Array, zone_id: String) -> void:
	for c: Node in root.get_children():
		root.remove_child(c)
		c.queue_free()
	torches.clear()
	mist = null
	if not applies(zone_id) or tiles.is_empty():
		return
	var th := look(zone_id)
	var flame_color := th["flame"] as Color
	var h := tiles.size()
	var w := (tiles[0] as Array).size()
	mist = FogVolume.new()
	mist.size = Vector3(float(w) + 2.0, 2.6, float(h) + 2.0)
	mist.position = Vector3(float(w) * 0.5 - 0.5, 0.3, float(h) * 0.5 - 0.5)
	var fm := FogMaterial.new()
	fm.density = th["mist_d"] as float
	fm.albedo = th["mist"] as Color
	fm.height_falloff = 0.8
	fm.edge_fade = 0.2
	mist.material = fm
	root.add_child(mist)

	var bowl_mesh := CylinderMesh.new()
	bowl_mesh.top_radius = 0.2
	bowl_mesh.bottom_radius = 0.11
	bowl_mesh.height = 0.14
	bowl_mesh.radial_segments = 8
	bowl_mesh.rings = 1
	var bowl_mat := StandardMaterial3D.new()
	bowl_mat.albedo_color = Color(0.16, 0.13, 0.11)
	bowl_mat.metallic = 0.6
	bowl_mat.roughness = 0.55
	var flame_mesh := SphereMesh.new()
	flame_mesh.radius = 0.11
	flame_mesh.height = 0.38
	flame_mesh.radial_segments = 8
	flame_mesh.rings = 4
	var flame_mat := StandardMaterial3D.new()
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.albedo_color = th["flame_core"] as Color
	flame_mat.emission_enabled = true
	flame_mat.emission = flame_color
	flame_mat.emission_energy_multiplier = 4.0

	for y: int in h:
		var row: Array = tiles[y]
		for x: int in row.size():
			if str(row[x]) != "torch":
				continue
			var top := Node3D.new()
			top.position = Vector3(float(x), POST_HEIGHT - 1.0, float(y))
			var bowl := MeshInstance3D.new()
			bowl.mesh = bowl_mesh
			bowl.material_override = bowl_mat
			bowl.position.y = 0.05
			top.add_child(bowl)
			var flame := MeshInstance3D.new()
			flame.name = "Flame"
			flame.mesh = flame_mesh
			flame.material_override = flame_mat
			flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			flame.position.y = 0.26
			top.add_child(flame)
			var light := OmniLight3D.new()
			light.light_color = flame_color
			light.light_energy = 2.2
			light.omni_range = 6.0
			light.omni_attenuation = 1.3
			light.shadow_enabled = false
			light.light_volumetric_fog_energy = 2.5
			light.position.y = 0.35
			light.set_meta("base_energy", 2.2)
			top.add_child(light)
			top.visible = false
			root.add_child(top)
			torches.append([Vector2i(x, y), top, light])


## Posts appear once their tile has been seen (sight 1 = in view, 2 = remembered).
func update_sight(zone: Dictionary) -> void:
	if torches.is_empty():
		return
	var rows: Array = zone.get("sight", []) as Array
	for t_var: Variant in torches:
		var t: Array = t_var as Array
		var p: Vector2i = t[0]
		var seen := false
		if p.y < rows.size():
			var row := str(rows[p.y])
			if p.x < row.length():
				var n := row.unicode_at(p.x) - 48
				seen = n == 1 or n == 2
		(t[1] as Node3D).visible = seen


## toward_cam: unit vector on the ground from the player toward the camera.
## The torch is held a little to that side, so the hero's front is lit and
## their shadow falls away from the view.
func tick(delta: float, player_pos: Vector3, toward_cam: Vector3, torch: OmniLight3D) -> void:
	if not active:
		return
	_t += delta
	var n := sin(_t * 9.0) * 0.5 + sin(_t * 23.0 + 1.3) * 0.3 + sin(_t * 3.7) * 0.2
	torch.light_energy = 3.3 * (1.0 + 0.06 * n)
	torch.position = player_pos + toward_cam * 0.6 + Vector3(0.08 * sin(_t * 2.3), 1.9 + 0.03 * n, 0.08 * cos(_t * 1.9))
	dust.global_position = player_pos + Vector3(0.0, 1.2, 0.0)
	for i: int in torches.size():
		var t: Array = torches[i] as Array
		var top := t[1] as Node3D
		if not top.visible:
			continue
		var f := sin(_t * 11.0 + float(i) * 1.7) * 0.6 + sin(_t * 23.7 + float(i) * 3.1) * 0.4
		(t[2] as OmniLight3D).light_energy = 2.2 * (0.88 + 0.12 * f)
		var flame := top.get_node("Flame") as Node3D
		flame.scale = Vector3(1.0 - 0.06 * f, 1.0 + 0.14 * f, 1.0 - 0.06 * f)


func _make_dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "DungeonDust"
	p.amount = 70
	p.lifetime = 7.0
	p.preprocess = 7.0
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-12, -4, -12), Vector3(24, 10, 24))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(3.2, 1.0, 3.2)
	pm.direction = Vector3(0, 1, 0)
	pm.spread = 180.0
	pm.initial_velocity_min = 0.02
	pm.initial_velocity_max = 0.09
	pm.gravity = Vector3(0, 0.015, 0)
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	pm.turbulence_noise_speed_random = 0.3
	pm.scale_min = 0.6
	pm.scale_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 1, 1, 0))
	ramp.set_color(1, Color(1, 1, 1, 0))
	ramp.add_point(0.25, Color(1, 1, 1, 1))
	ramp.add_point(0.75, Color(1, 1, 1, 1))
	var rt := GradientTexture1D.new()
	rt.gradient = ramp
	pm.color_ramp = rt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(0.035, 0.035)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(1.0, 0.82, 0.58, 0.4)
	quad.material = m
	p.draw_pass_1 = quad
	return p

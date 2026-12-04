extends RefCounted
## Dungeon atmosphere: dark ambient so the torch pool does the work, warm
## flickering torch posts, a low mist that lights up around flames, and dust
## drifting through the player's light. Presentation only.
##
## Floors in LIT_FLOORS get it. dungeon_1 first; the rest wait for Garth's yes
## on the look (handoff Dec 3).
##
## Budget: one shadowed omni (the player's torch) plus the sun; torch-post
## lights never cast shadows. Torch posts are hidden until their tile is seen,
## so no flame gives away an unexplored room.

const LIT_FLOORS := ["dungeon_1"]

# Moss-Sunken Reliquary: warm grey stone with a little green in it.
const FLOOR_COLOR := Color(0.33, 0.33, 0.30)
const WALL_COLOR := Color(0.34, 0.35, 0.32)
const CAP_TINT := Color(0.10, 0.10, 0.11) # rock tops between rooms
const FLAME_COLOR := Color(1.0, 0.62, 0.32)
const POST_HEIGHT := 2.4 # tall box from y = -1, so the post top sits at 1.4
const POST_WIDTH := 0.26

var root: Node3D
var dust: GPUParticles3D
var mist: FogVolume
var torches: Array = [] # [Vector2i tile, Node3D post top, OmniLight3D]
var active := false
var _t := 0.0
var _saved := {}


static func applies(zone_id: String) -> bool:
	return zone_id in LIT_FLOORS


## Stone textures for the terrain material: wall set on the tall MultiMesh,
## floor set on the flat one. Asset Gate: docs/asset-gate/dungeon1-stone-2026-12-03/.
static func apply_stone(mat: ShaderMaterial, tall: bool) -> void:
	var set_name := "d1_wall" if tall else "d1_floor"
	var dir := "res://assets/textures/dungeon_1/"
	var alb := load(dir + set_name + "_albedo.webp") as Texture2D
	if alb == null:
		return
	mat.set_shader_parameter("stone_on", 1.0)
	mat.set_shader_parameter("stone_albedo", alb)
	mat.set_shader_parameter("stone_normal", load(dir + set_name + "_normal.webp") as Texture2D)
	mat.set_shader_parameter("stone_rough", load(dir + set_name + "_roughness.webp") as Texture2D)
	mat.set_shader_parameter("stone_scale", 0.3 if tall else 0.2)
	mat.set_shader_parameter("stone_gain", 2.0)
	mat.set_shader_parameter("stone_normal_depth", 0.55)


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
	sun.light_color = Color(0.55, 0.64, 0.88)
	sun.light_energy = 0.12
	# Too dim to cast a visible shadow; its two passes go to the torch instead.
	sun.shadow_enabled = false
	env.ambient_light_color = Color(0.30, 0.32, 0.38)
	env.ambient_light_energy = 0.14
	env.background_color = Color(0.010, 0.010, 0.014)
	env.fog_light_color = Color(0.05, 0.05, 0.06)
	env.fog_density = 0.003
	env.tonemap_exposure = 1.18
	env.ssao_intensity = 3.0
	env.glow_intensity = 0.7
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	# Volumetric fog only lives inside the mist volume (density 0 elsewhere).
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_albedo = Color(0.78, 0.76, 0.70)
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
	var h := tiles.size()
	var w := (tiles[0] as Array).size()
	mist = FogVolume.new()
	mist.size = Vector3(float(w) + 2.0, 2.6, float(h) + 2.0)
	mist.position = Vector3(float(w) * 0.5 - 0.5, 0.3, float(h) * 0.5 - 0.5)
	var fm := FogMaterial.new()
	fm.density = 0.08
	fm.albedo = Color(0.80, 0.82, 0.74)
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
	flame_mat.albedo_color = Color(1.0, 0.78, 0.42)
	flame_mat.emission_enabled = true
	flame_mat.emission = FLAME_COLOR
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
			light.light_color = FLAME_COLOR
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

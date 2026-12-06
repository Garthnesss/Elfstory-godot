shader_type spatial;

// Painted-diorama tile material for the terrain MultiMeshes (Main.gd).
// The MultiMesh instance colour (COLOR) is the tile's base colour; this
// shader adds what flat boxes lack: per-tile tone jitter, painted mottling,
// a darkened rim on every face so each box reads as a bevelled block, and
// stone courses + a dark foot on tall sides so walls sit *in* the ground.
//
// Cutaway (tall MultiMesh only): fragments inside a cylinder from the
// player toward the camera dissolve with a screen-door dither, so walls
// and trees in front of the player never hide them or their telegraphs.

uniform float courses = 0.0;          // 1 = draw stone courses on tall sides
uniform float cutaway = 0.0;          // 1 = enable the camera cutaway
uniform vec3 player_pos = vec3(0.0);
uniform vec3 cam_pos = vec3(0.0, 30.0, 14.0); // real camera, also used in the shadow pass
uniform float cut_radius = 1.8;
uniform vec4 cap_tint : source_color = vec4(0.16, 0.15, 0.19, 1.0);

// Stone textures (dungeon floors in DungeonLook.LIT_FLOORS). Boxes are
// axis-aligned, so each face projects from world space along its own axis
// (top: xz, sides: zy or xy), with a hand-built tangent basis for the normal map.
uniform float stone_on = 0.0;
uniform sampler2D stone_albedo : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_rough : hint_roughness_r, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float stone_scale = 0.4;    // texture repeats per world unit
uniform float stone_gain = 2.0;     // texture * tile colour * gain
uniform float stone_normal_depth = 0.8;
uniform float stone_rough_mul = 1.0; // per floor theme: obsidian and ice are glossier
// Lit dungeon floors (DungeonShape): boxes run down to y = -3 and their
// sides fade to black below the floor, so the edge of what you've seen falls
// away into the void instead of showing a floating slab.
uniform float sink_fade = 0.0;

uniform float fog_on = 0.0;
uniform sampler2D fog_tex : filter_linear, repeat_disable;
uniform sampler2D fog_exact : filter_nearest, repeat_disable;
uniform vec2 fog_size = vec2(1.0);

// 1 = in sight, 0.45 = remembered, 0 = never seen. One texel per tile.
float seen_at(vec2 world_xz) {
	return mix(1.0, texture(fog_tex, (world_xz + 0.5) / fog_size).r, fog_on);
}

varying vec3 local_pos;
varying vec3 local_nrm;
varying vec3 world_pos;
varying vec3 tile_origin;
varying vec3 box_scale;
varying float interior;
varying float bed;
// DungeonDress set dressing (Main.gd custom data b/a): painted pieces (cloth,
// bone, iron) skip the stone texture (b = 1); glow > 0 makes brazier coals
// emissive. Floor hazards on lit floors (b = 2..5, Main.gd HAZARD_FX): the
// tile top gets an animated glow of its own, a = strength.
varying float paint;
varying float glow;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), u.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), u.x), u.y);
}

float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.13 + 7.1) * 0.3 + vnoise(p * 4.7 + 3.3) * 0.15;
}

// 4x4 Bayer threshold for the screen-door cutaway.
float bayer4(vec2 frag) {
	int x = int(mod(frag.x, 4.0));
	int y = int(mod(frag.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[idx] + 0.5) / 16.0;
}

void vertex() {
	local_pos = VERTEX;
	interior = INSTANCE_CUSTOM.r;
	bed = INSTANCE_CUSTOM.g;
	paint = INSTANCE_CUSTOM.b;
	glow = INSTANCE_CUSTOM.a;
	local_nrm = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	tile_origin = MODEL_MATRIX[3].xyz;
	box_scale = vec3(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz), length(MODEL_MATRIX[2].xyz));
}

void fragment() {
	// Pond bed: one flat colour under the water sheet. The painted rim and
	// mottling are what read as a broken texture through the surface.
	if (bed > 0.5) {
		if (fog_on > 0.5 && texture(fog_exact, (tile_origin.xz + 0.5) / fog_size).r < 0.02) {
			discard;
		}
		vec3 deep = vec3(0.04, 0.13, 0.18);
		float seen = max(seen_at(mix(tile_origin.xz, world_pos.xz, 0.5)), 0.22 * fog_on);
		deep = mix(vec3(dot(deep, vec3(0.3, 0.59, 0.11))) * vec3(0.42, 0.45, 0.58), deep, smoothstep(0.40, 0.95, seen)) * smoothstep(0.0, 0.4, seen);
		ALBEDO = deep;
		ROUGHNESS = 1.0;
		SPECULAR = 0.04;
	} else {

	vec3 base = COLOR.rgb;
	// Per-tile tone jitter: no two blocks are quite the same paint.
	float jitter = hash12(floor(tile_origin.xz) + 0.37) - 0.5;
	base *= 1.0 + jitter * 0.14;

	bool top = local_nrm.y > 0.5;
	vec2 face_uv = top ? world_pos.xz : (abs(local_nrm.x) > 0.5 ? world_pos.zy : world_pos.xy);
	float mott = fbm(face_uv * 2.6 + tile_origin.xz * 0.13);
	float rough = 0.92;
	vec3 stone_n = vec3(0.0);
	bool painted = paint > 0.5 && paint < 1.5;
	int hazard = paint > 1.5 ? int(round(paint)) - 2 : -1;
	if (painted) {
		// Cloth, bone and iron: their own colour with a soft painted mottle.
		base *= mix(0.9, 1.06, mott);
		rough = 0.85;
	} else if (stone_on > 0.5) {
		// Sides: image up is world up. Tops: world xz.
		vec2 suv = (top ? world_pos.xz : vec2(face_uv.x, -face_uv.y)) * stone_scale;
		// Value from the texture, hue from the approved palette (COLOR).
		vec3 sraw = texture(stone_albedo, suv).rgb;
		vec3 stex = mix(vec3(dot(sraw, vec3(0.3, 0.59, 0.11))), sraw, 0.35) * stone_gain;
		// Wall tops stay quiet: mostly flat paint, a hint of the stone.
		base *= (top && courses > 0.5) ? mix(vec3(1.15), stex, 0.3) : stex;
		base *= mix(0.94, 1.04, mott); // keep a little painted variation
		rough = texture(stone_rough, suv).r * stone_rough_mul;
		vec3 tn = texture(stone_normal, suv).rgb * 2.0 - 1.0;
		tn.xy *= stone_normal_depth;
		vec3 N = normalize(local_nrm);
		vec3 T = top ? vec3(1.0, 0.0, 0.0) : (abs(N.x) > 0.5 ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0));
		vec3 B = top ? vec3(0.0, 0.0, 1.0) : vec3(0.0, -1.0, 0.0);
		stone_n = normalize(T * tn.x + B * tn.y + N * tn.z);
	} else {
		base *= mix(0.86, 1.1, mott);
	}

	// Rim: distance to the nearest edge of the face, in world units.
	vec3 half_ext = box_scale * 0.5;
	vec3 d = half_ext - abs(local_pos * box_scale);
	float edge;
	if (top) {
		edge = min(d.x, d.z);
	} else if (abs(local_nrm.x) > 0.5) {
		edge = min(d.z, d.y);
	} else {
		edge = min(d.x, d.y);
	}
	// Dressing pieces are thin: a narrow, light rim or they would go all dark.
	float rim = smoothstep(0.0, painted ? 0.012 : 0.07, edge);
	base *= mix(painted ? 0.82 : 0.68, 1.0, rim);

	if (!top) {
		// Dark foot where the side meets the floor (fake contact shadow).
		float foot = smoothstep(0.0, 0.55, world_pos.y);
		base *= mix(0.55, 1.0, foot);
		base *= mix(1.0, smoothstep(-1.8, 0.0, world_pos.y), sink_fade);
		if (courses > 0.5 && stone_on < 0.5 && !painted) {
			float fy = world_pos.y * 2.2;
			float row = floor(fy);
			float av = ((abs(local_nrm.x) > 0.5 ? world_pos.z : world_pos.x) + mod(row, 2.0) * 0.45) * 1.1;
			float dh = min(fract(fy), 1.0 - fract(fy)) / 2.2;
			float dv = min(fract(av), 1.0 - fract(av)) / 1.1;
			float grout = 1.0 - smoothstep(0.012, 0.03, min(dh, dv));
			base *= mix(1.0, 0.7, grout);
			base *= 1.0 + (hash12(vec2(row, floor(av))) - 0.5) * 0.14;
		}
	}

	if (cutaway > 0.5) {
		vec3 cam = cam_pos;
		vec3 a = player_pos + vec3(0.0, 0.6, 0.0);
		vec3 ab = cam - a;
		float t = clamp(dot(world_pos - a, ab) / dot(ab, ab), 0.0, 1.0);
		float dist = length(world_pos - (a + ab * t));
		// Only geometry between the player and the camera, above their feet.
		float inside = (1.0 - smoothstep(cut_radius * 0.55, cut_radius, dist)) * step(0.04, t)
			* step(0.15, world_pos.y);
		if (inside > bayer4(FRAGCOORD.xy)) {
			discard;
		}
	}

	if (top && interior > 0.5) {
		// Rock enclosed by rock: one dark earth mass the rooms are carved
		// into. No per-block rim, so it never reads as a grid of boxes.
		float m2 = fbm(world_pos.xz * 0.9);
		base = cap_tint.rgb * mix(0.75, 1.2, m2) * mix(0.9, 1.05, mott);
	}

	// A whole block is either known or not (no ragged half-walls); only the
	// shading blends softly toward the edge of sight.
	if (fog_on > 0.5 && texture(fog_exact, (tile_origin.xz + 0.5) / fog_size).r < 0.02) {
		discard;
	}
	float seen = max(seen_at(mix(tile_origin.xz, world_pos.xz, 0.5)), 0.22 * fog_on);
	base = mix(vec3(dot(base, vec3(0.3, 0.59, 0.11))) * vec3(0.42, 0.45, 0.58), base, smoothstep(0.40, 0.95, seen)) * smoothstep(0.0, 0.4, seen);
	ALBEDO = base;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
	if (hazard >= 0) {
		// The hazard's hue lives in its glow; the stone under it (top, sides
		// and rim) takes the floor's value, not the pale hazard colour's.
		float lum_c = max(dot(COLOR.rgb, vec3(0.3, 0.59, 0.11)), 0.05);
		ALBEDO = mix(vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))), ALBEDO, 0.25) * (0.3 / lum_c);
	}
	if (hazard >= 0 && top) {
		// Theme hazards, top face only, in tile-local 0..1 coordinates.
		vec2 q = world_pos.xz - tile_origin.xz; // -0.5..0.5
		float ph = hash12(tile_origin.xz + 3.1) * 6.2831;
		vec3 e = vec3(0.0);
		if (hazard == 0) {
			// Spore pool: dark sunk pool, glowing spores that swell and fade.
			float pool = 1.0 - smoothstep(0.30, 0.46, length(q * vec2(1.0, 1.15)));
			ALBEDO = mix(ALBEDO, ALBEDO * vec3(0.35, 0.55, 0.40), pool);
			vec2 g = q * 7.0 + ph;
			vec2 cell = floor(g);
			vec2 f = fract(g) - 0.5;
			vec2 jit = vec2(hash12(cell), hash12(cell + 7.7)) - 0.5;
			float d = length(f - jit * 0.5);
			float beat = 0.5 + 0.5 * sin(TIME * (1.2 + hash12(cell + 2.0)) + hash12(cell) * 6.28);
			float spot = (1.0 - smoothstep(0.05, 0.16 + 0.06 * beat, d)) * pool;
			e = COLOR.rgb * (spot * (0.6 + 1.4 * beat) + pool * 0.18);
		} else if (hazard == 1) {
			// Frost vent: rime crust and a central slot that breathes cold light.
			float slot = 1.0 - smoothstep(0.03, 0.09, abs(q.x + 0.08 * sin(q.y * 9.0 + ph)));
			slot *= 1.0 - smoothstep(0.28, 0.38, abs(q.y));
			float rime = smoothstep(0.45, 0.9, fbm(world_pos.xz * 9.0));
			ALBEDO *= mix(vec3(1.0), vec3(1.25, 1.4, 1.6), rime * 0.6); // after the fog, so scale it
			float puff = pow(0.5 + 0.5 * sin(TIME * 1.6 + ph), 3.0);
			// Kept under ~1: Forward+ glow washes brighter emission to white.
			e = COLOR.rgb * vec3(0.55, 0.8, 1.0) * slot * (0.15 + 0.5 * puff);
		} else if (hazard == 2) {
			// Ember crust: black crust over glowing cracks that breathe.
			float n = fbm(world_pos.xz * 5.0 + ph);
			float crack = 1.0 - smoothstep(0.02, 0.1, abs(n - 0.5));
			// Near-black crust; the cracks have no albedo of their own, so
			// only their (saturated, under ~1) glow shows there.
			ALBEDO *= 0.35 * (1.0 - crack);
			float breathe = 0.7 + 0.3 * sin(TIME * 1.3 + ph + n * 4.0);
			e = vec3(1.0, 0.32, 0.06) * (crack * breathe * 0.85 + 0.06);
		} else {
			// Shock rune: a ring, a cross and a flicker.
			float r = length(q);
			float ring = 1.0 - smoothstep(0.012, 0.03, abs(r - 0.32));
			vec2 aq = abs(mat2(vec2(0.7071, 0.7071), vec2(-0.7071, 0.7071)) * q);
			float cross = (1.0 - smoothstep(0.01, 0.025, min(aq.x, aq.y))) * step(r, 0.3);
			float inner = 1.0 - smoothstep(0.012, 0.03, abs(r - 0.18));
			float flick = 0.55 + 0.45 * step(0.35, fract(sin(floor(TIME * 9.0) + ph) * 43758.5));
			float pulse = 0.6 + 0.4 * sin(TIME * 2.2 + ph);
			e = COLOR.rgb * max(max(ring, cross), inner) * flick * pulse * 1.8;
		}
		EMISSION = e * glow * smoothstep(0.40, 0.95, seen);
	} else if (glow > 0.0 && hazard < 0) { // a hazard tile's sides never glow
		// Coals glow only while in sight, flickering a little per brazier.
		float flick = 0.85 + 0.15 * sin(TIME * 7.0 + hash12(tile_origin.xz) * 40.0) * sin(TIME * 3.1 + tile_origin.x);
		EMISSION = COLOR.rgb * glow * flick * smoothstep(0.40, 0.95, seen) * mix(0.8, 1.2, mott);
	}
	if (stone_on > 0.5 && !painted && !(top && interior > 0.5)) {
		NORMAL = normalize((VIEW_MATRIX * vec4(stone_n, 0.0)).xyz);
	}
	}
}

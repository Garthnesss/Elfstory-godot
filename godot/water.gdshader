shader_type spatial;

// Oakhaven spring pond. One smooth sheet over the water tiles: slow ripples,
// no tile grid, and normals in view space so the highlight does not crawl.
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.20, 0.48, 0.52, 0.90);
uniform vec4 deep_color : source_color = vec4(0.05, 0.18, 0.28, 0.96);
uniform float wave_speed : hint_range(0.0, 4.0) = 0.45;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz;
	float t = TIME * wave_speed;
	// Kept low. A finer sine aliases into a flickering grid from the diorama camera.
	float w1 = sin(uv.x * 1.05 + t + sin(uv.y * 0.65 + t * 0.55));
	float w2 = sin(uv.y * 1.25 - t * 0.7 + uv.x * 0.45);
	float mixv = clamp(0.40 + 0.34 * w1 + 0.22 * w2, 0.0, 1.0);
	vec3 col = mix(deep_color.rgb, shallow_color.rgb, mixv);
	float glint = smoothstep(0.78, 0.98, w1 * 0.5 + 0.5);
	col = mix(col, vec3(0.94, 0.90, 0.76), glint * 0.16);
	vec3 world_n = normalize(vec3(
		-cos(uv.x * 1.05 + t) * 0.12,
		1.0,
		-cos(uv.y * 1.25 - t * 0.7) * 0.10));
	NORMAL = normalize((VIEW_MATRIX * vec4(world_n, 0.0)).xyz);
	ALBEDO = col;
	ALPHA = mix(deep_color.a, shallow_color.a, mixv);
	ROUGHNESS = mix(0.28, 0.48, 1.0 - glint);
	SPECULAR = 0.28;
}

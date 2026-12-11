shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

// Delicate Wispy Translucent Victorian Chimney & Steam Plume Shader (matches Victoria 3 Shanghai smoke!)
uniform float time_sec = 0.0;

varying vec2 v_uv;
varying float v_seed;
varying float v_phase;

float hash21(vec2 p) {
	ivec2 ip = ivec2(floor(p + 0.5));
	uint h = uint(ip.x) * 374761393u + uint(ip.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 0x00ffffffu) * (1.0 / 16777216.0);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_uv = UV;
	vec3 org = MODEL_MATRIX[3].xyz;
	v_seed = hash21(floor(org.xz * 8.0));
	v_phase = clamp(INSTANCE_CUSTOM.x, 0.0, 1.0);
	// Soft camera-facing billboard quad so chimney puffs look airy and volumetric from every tilt angle!
	vec4 view_center = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
	float sx = length(MODELVIEW_MATRIX[0].xyz);
	float sy = length(MODELVIEW_MATRIX[1].xyz);
	vec4 view_pos = view_center + vec4(VERTEX.x * sx, -VERTEX.z * sy, 0.0, 0.0);
	POSITION = PROJECTION_MATRIX * view_pos;
}

void fragment() {
	vec2 d = v_uv * 2.0 - 1.0;
	float r2 = dot(d, d);
	if (r2 > 1.0) {
		discard;
	}
	float wisp_n = noise2d(v_uv * 4.2 + vec2(v_seed * 13.7, -time_sec * 0.45)) * 0.62
				 + noise2d(v_uv * 9.5 + vec2(-v_seed * 7.1, time_sec * 0.35)) * 0.38;
	float radial = pow(max(1.0 - r2, 0.0), 1.85) * (0.48 + 0.68 * wisp_n);
	float fade = sin(clamp(v_phase, 0.02, 0.98) * 3.14159265);
	float alpha = clamp(radial * (0.55 + 0.45 * fade) * 0.42, 0.0, 0.36);
	if (alpha < 0.015) {
		discard;
	}
	// Warm sunlit top edge vs cool grey-blue wispy smoke underside
	vec3 smoke_col = mix(vec3(0.76, 0.79, 0.83), vec3(0.96, 0.94, 0.90), clamp(0.55 - d.y * 0.45 + wisp_n * 0.25, 0.0, 1.0));
	ALBEDO = smoke_col;
	ALPHA = alpha;
}

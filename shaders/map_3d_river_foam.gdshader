shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// GPU-Instanced Bridge Pier Downstream Whitewater Wake & Eddy Foam Shader (Victoria 3 Standard):
// - Hugs the exact recessed river water surface height (zero floating or terrain z-fighting)
// - Animates scrolling frothy V-wakes & turbulent bubbling plumes trailing downstream behind bridge piers
// - Single MultiMeshInstance3D draw call for all bridge pier wakes worldwide!

uniform sampler2D relief_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;

uniform float has_dem_tex = 1.0;
uniform float max_relief_h = 4.4;
uniform float water_level = -0.22;
uniform float grid_step_world = 0.35;
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P0/P1 Tunable Bridge Pier Wake Controls ---
uniform float foam_intensity : hint_range(0.0, 2.0) = 0.72;
uniform float foam_flow_speed : hint_range(0.2, 2.5) = 1.05;
uniform float foam_edge_noise : hint_range(0.0, 1.0) = 0.72;
uniform float river_trough_depth : hint_range(0.02, 0.30) = 0.120;
uniform float river_trough_slope_softness : hint_range(0.05, 0.50) = 0.30;

varying vec3 v_world_pos;
varying vec2 v_uv;
varying float v_seed;

float hash21(vec2 p) {
	ivec2 ip = ivec2(floor(p + 0.5));
	uint h = uint(ip.x) * 374761393u + uint(ip.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 0x00ffffffu) * (1.0 / 16777216.0);
}

float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float sample_dem_elev(vec4 r) {
	return (r.r * 255.0 * 256.0 + r.g * 255.0) / 65535.0;
}

float shape_relief_h(float elev) {
	float e = clamp(elev, 0.0, 1.0);
	return (e * 0.30 + pow(e, 1.32) * 0.70) * max_relief_h;
}

float sample_wake_y(vec2 uv) {
	vec2 wuv = vec2(fract(uv.x), clamp(uv.y, 0.001, 0.999));
	vec4 r = textureLod(relief_tex, wuv, 0.0);
	if (has_dem_tex > 0.5) {
		float elev = sample_dem_elev(r);
		vec4 wd = textureLod(water_tex, wuv, 0.0);
		float base_h = shape_relief_h(elev);
		float bowl = smoothstep(clamp(0.62 - river_trough_slope_softness * 0.46, 0.34, 0.72), 0.96, wd.a);
		float chan = bowl * bowl * (3.0 - 2.0 * bowl);
		float water_recess = (river_trough_depth * 0.28 + 0.018 * smoothstep(0.01, 0.12, elev)) * (0.35 + 0.65 * chan);
		float river_y = max(water_level + 0.004, base_h - water_recess);
		float coast_slope = smoothstep(0.18, 0.68, wd.g);
		return mix(river_y, water_level + 0.003, coast_slope);
	}
	return max(water_level + 0.01, shape_relief_h(r.b));
}

void vertex() {
	vec4 wp4 = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 tuv = vec2(wp4.x / world_base_w, (wp4.z - world_base_y) / world_base_h);
	float wy = sample_wake_y(tuv);
	float d_cam = length(cam_world_pos - vec3(wp4.x, wy, wp4.z));
	float lift = clamp(0.010 + grid_step_world * 0.025 + max(d_cam - 95.0, 0.0) * 0.00024, 0.010, 0.085);
	wp4.y = wy + lift;
	VERTEX = (inverse(MODEL_MATRIX) * wp4).xyz;
	v_world_pos = wp4.xyz;
	v_uv = UV;
	v_seed = hash21(floor(MODEL_MATRIX[3].xz * 6.0));
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float dist = length(cam_world_pos - v_world_pos);
	float dist_vis = 1.0 - smoothstep(48.0, 108.0, dist);
	if (dist_vis < 0.01 || foam_intensity < 0.01) {
		discard;
	}

	// UV.x in [0..1] across river width (-1..+1), UV.y in [0..1] from pier cutwater (0) trailing downstream (1)
	float x_c = v_uv.x * 2.0 - 1.0;
	float ax = abs(x_c);
	float y = v_uv.y;

	// Dual-phase downstream-scrolling turbulent whitewater streaks
	float t_spd = time_sec * 1.45 * foam_flow_speed;
	float ph0 = fract(t_spd * 0.55 + v_seed);
	float ph1 = fract(t_spd * 0.55 + v_seed + 0.5);
	float b_ph = abs(2.0 * ph0 - 1.0);

	float n0 = noise2d(vec2(x_c * 16.5 + v_seed * 13.0, y * 17.5 - ph0 * 8.5)) * 0.50
			 + noise2d(vec2(x_c * 38.0 - v_seed * 5.7, y * 40.0 - ph0 * 16.0)) * 0.50;
	float n1 = noise2d(vec2(x_c * 16.5 + v_seed * 13.0 + 4.3, y * 17.5 - ph1 * 8.5)) * 0.50
			 + noise2d(vec2(x_c * 38.0 - v_seed * 5.7 + 9.1, y * 40.0 - ph1 * 16.0)) * 0.50;
	float froth_n = mix(n0, n1, b_ph);

	// Central pier split V-wake + frothy lee eddy + subtle side-abutment shear turbulence
	float v_arm_x = mix(0.06, 0.44, pow(y, 0.82));
	float v_arms = exp(-pow((ax - v_arm_x) / mix(0.065, 0.125, y), 2.0)) * (1.0 - y * 0.62);
	float lee_churn = exp(-pow(ax / mix(0.11, 0.20, y), 2.0)) * exp(-y * 2.35) * 0.84;
	float side_eddy = exp(-pow((ax - 0.70) / 0.11, 2.0)) * exp(-y * 3.4) * 0.42;

	// Upstream bow wave collar right at the pier nose (y near 0.04..0.16)
	float bow_wave = exp(-pow((y - 0.08) / 0.050, 2.0)) * exp(-pow(ax / 0.18, 2.0)) * 0.78;

	float mask_env = smoothstep(0.0, 0.06, y) * (1.0 - smoothstep(0.56, 1.0, y)) * (1.0 - smoothstep(0.74, 1.0, ax));
	float wake_shape = (v_arms * 0.84 + lee_churn + side_eddy + bow_wave) * mask_env;
	float eroded = wake_shape * smoothstep(0.32 - foam_edge_noise * 0.08, 0.78 + foam_edge_noise * 0.12, froth_n + wake_shape * 0.36);
	float alpha = clamp(eroded * foam_intensity * dist_vis * 0.62, 0.0, 0.58);
	if (alpha < 0.015) {
		discard;
	}

	// Hide wake foam if river is frozen solid in deep winter
	vec2 map_uv = vec2(fract(v_world_pos.x / world_base_w), clamp((v_world_pos.z - world_base_y) / world_base_h, 0.001, 0.999));
	float real_lat = 79.453125 * (1.0 - 2.0 * map_uv.y) + 10.0;
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	float frozen = smoothstep(48.0, 62.0, abs(real_lat)) * hemi_w;
	alpha *= (1.0 - frozen * 0.92);
	if (alpha < 0.015) {
		discard;
	}

	vec3 foam_col = mix(vec3(0.70, 0.78, 0.80), vec3(0.92, 0.94, 0.93), clamp(wake_shape * 0.85 + froth_n * 0.35, 0.0, 1.0));

	// Match terrain cloud shadows & horizon depth fog
	vec2 wp = v_world_pos.xz;
	float cloud_sh_n = noise2d(wp * 0.0075 + vec2(time_sec * 0.012, -time_sec * 0.005)) * 0.62
					 + noise2d(wp * 0.0175 + vec2(time_sec * 0.018, 5.7)) * 0.38;
	foam_col *= mix(vec3(1.0), vec3(0.74, 0.82, 0.93), smoothstep(0.46, 0.82, cloud_sh_n) * 0.34);

	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);
	float fog_start = clamp(length(cam_world_pos - vec3(cam_world_pos.x, 0.0, cam_world_pos.z)) * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * 0.28;
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.46);
	foam_col = mix(foam_col, fog_col, fog);

	ALBEDO = foam_col;
	ALPHA = alpha;
	METALLIC = 0.0;
	ROUGHNESS = 0.48;
	SPECULAR = 0.34;
}

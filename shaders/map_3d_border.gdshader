shader_type spatial;
render_mode cull_disabled, unshaded, depth_draw_never, blend_mix;

uniform sampler2D relief_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;
uniform float has_dem_tex = 0.0;
uniform float max_relief_h = 4.4;
uniform float zoom_level = 2.5;
uniform float grid_step_world = 1.0;
uniform float border_width = 0.20;
uniform float height_lift = 0.05;
uniform float is_dashed = 0.0;
uniform float dash_freq = 1.8;
uniform float has_contrast_rim = 0.0;
uniform float is_frontline = 0.0;
uniform float time_sec = 0.0;
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

varying vec2 v_uv;
varying float v_dist;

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

float ridge_detail(vec2 uv) {
	vec2 p = vec2(uv.x * 360.0, uv.y * 158.9);
	vec2 warp = vec2(noise2d(p * 0.42 + vec2(3.7, 9.1)), noise2d(p * 0.42 + vec2(14.3, 2.8))) - 0.5;
	vec2 pw = p + warp * 1.15;
	float r1 = noise2d(pw) * 2.0 - 1.0;
	float r2 = noise2d(pw * 2.15 + vec2(13.7, 7.3)) * 2.0 - 1.0;
	float r3 = noise2d(pw * 4.55 + vec2(5.1, 19.4)) * 2.0 - 1.0;
	float r4 = noise2d(pw * 9.20 - vec2(8.3, 4.6)) * 2.0 - 1.0;
	float n1 = 1.0 - sqrt(r1 * r1 + 0.018);
	float n2 = 1.0 - sqrt(r2 * r2 + 0.018);
	float n3 = 1.0 - sqrt(r3 * r3 + 0.020);
	float n4 = 1.0 - sqrt(r4 * r4 + 0.025);
	float sig1 = n1 * n1;
	float sig2 = n2 * n2 * (0.45 + 0.55 * sig1);
	return sig1 * 0.50 + sig2 * 0.28 + n3 * n3 * 0.14 + n4 * n4 * 0.08;
}

float shape_relief_h(float elev) {
	float e = clamp(elev, 0.0, 1.0);
	return (e * 0.30 + pow(e, 1.32) * 0.70) * max_relief_h;
}

float sample_border_y(vec2 uv) {
	vec2 wuv = vec2(fract(uv.x), clamp(uv.y, 0.001, 0.999));
	vec4 r = textureLod(relief_tex, wuv, 0.0);
	float elev = (r.r * 255.0 * 256.0 + r.g * 255.0) / 65535.0;
	vec4 wd = textureLod(water_tex, wuv, 0.0);
	float ridge_sharp = r.a;
	float lake_damp = 1.0 - clamp(wd.r * 1.8, 0.0, 1.0);
	float ocean_damp = 1.0 - smoothstep(0.15, 0.55, wd.g);
	float mountain_mask = smoothstep(0.06, 0.30, elev) * smoothstep(0.10, 0.46, ridge_sharp);
	float crag_lod = 1.0 - smoothstep(0.65, 2.8, grid_step_world);
	float rd = ridge_detail(wuv);
	float crag = (rd - 0.45) * 0.14 * (mountain_mask * 0.65 + ridge_sharp * 0.55) * crag_lod * lake_damp * ocean_damp;
	float base_h = shape_relief_h(elev);
	float strata_step = sin(base_h * 4.4 + rd * 2.6) * 0.020 * mountain_mask * crag_lod * lake_damp;
	float river_bowl = smoothstep(0.48, 0.96, wd.a);
	float river_chan = river_bowl * river_bowl * (3.0 - 2.0 * river_bowl);
	float river_trough = river_chan * (0.120 + 0.068 * smoothstep(0.01, 0.12, elev)) * (1.0 - smoothstep(0.32, 0.72, max(wd.r, wd.g)));
	return max(-0.18, base_h + (crag + strata_step) * smoothstep(0.025, 0.09, elev) - river_trough);
}

void vertex() {
	v_uv = UV;
	v_dist = UV.x;
	// Extrude sideways in XZ plane along vertex NORMAL stored per half-ribbon side (-1 / +1 in UV.y)
	float side = UV.y * 2.0 - 1.0;
	VERTEX.xz += NORMAL.xz * (side * border_width);
	if (has_dem_tex > 0.5) {
		vec4 world_raw = MODEL_MATRIX * vec4(VERTEX, 1.0);
		vec2 tuv = vec2(world_raw.x / world_base_w, (world_raw.z - world_base_y) / world_base_h);
		VERTEX.y = sample_border_y(tuv) + height_lift;
	} else {
		VERTEX.y += height_lift;
	}
}

void fragment() {
	float edge_t = abs(v_uv.y * 2.0 - 1.0);
	if (is_frontline > 0.5) {
		// Victoria 3 animated burning ember war frontline (hot golden core + flickering vermilion fire edge)
		float flame_n = noise2d(vec2(v_dist * 4.5 - time_sec * 1.6, v_uv.y * 5.0 + time_sec * 2.2)) * 0.62
					  + noise2d(vec2(v_dist * 11.0 + time_sec * 2.4, v_uv.y * 9.0)) * 0.38;
		float edge_wobble = clamp(edge_t + (flame_n - 0.5) * 0.42, 0.0, 1.0);
		float hot_core = exp(-pow(edge_wobble / 0.28, 2.0));
		float fire_body = 1.0 - smoothstep(0.28, 0.92, edge_wobble);
		float ember_pulse = 0.82 + 0.18 * sin(v_dist * 6.0 - time_sec * 4.2 + flame_n * 4.0);
		vec3 fire_col = mix(vec3(0.88, 0.18, 0.03), vec3(1.0, 0.72, 0.18), smoothstep(0.15, 0.75, fire_body * ember_pulse));
		fire_col = mix(fire_col, vec3(1.0, 0.96, 0.78), hot_core * 0.88);
		ALBEDO = fire_col * (1.18 + 0.25 * hot_core);
		ALPHA = clamp(fire_body * (0.76 + 0.24 * flame_n), 0.0, 0.96);
	} else {
		float dash = 1.0;
		if (is_dashed > 0.5) {
			float f = fract(v_dist * dash_freq);
			dash = smoothstep(0.08, 0.16, f) * (1.0 - smoothstep(0.62, 0.70, f));
		}
		if (has_contrast_rim > 0.5) {
			float rim_mask = 1.0 - smoothstep(0.76, 1.0, edge_t);
			float core_blend = 1.0 - smoothstep(0.44, 0.72, edge_t);
			float pulse = 0.88 + 0.12 * sin(time_sec * 3.0);
			ALBEDO = mix(vec3(0.09, 0.07, 0.04), COLOR.rgb * (0.94 + 0.12 * pulse), core_blend);
			ALPHA = COLOR.a * rim_mask * dash * pulse;
		} else {
			float alpha_profile = 1.0 - smoothstep(0.32, 1.0, edge_t);
			ALBEDO = COLOR.rgb;
			ALPHA = COLOR.a * alpha_profile * dash;
		}
	}
}

shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform float time_sec = 0.0;
uniform float fx_opacity = 1.0;

varying vec2 v_uv;
varying vec4 v_custom;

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
	v_custom = INSTANCE_CUSTOM;
	float kind = v_custom.y;
	if (kind >= 0.75) {
		// Camera-facing soft view-space billboard for breaking sea-spray mist (kind=1) & sunlit diamond sparkles (kind=2)
		vec4 view_center = MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0);
		float sx = length(MODELVIEW_MATRIX[0].xyz);
		float sy = length(MODELVIEW_MATRIX[1].xyz);
		vec4 view_pos = view_center + vec4(VERTEX.x * sx, -VERTEX.z * sy, 0.0, 0.0);
		POSITION = PROJECTION_MATRIX * view_pos;
	} else {
		// World-space water surface ribbons for rolling coastal surf crests (kind=0) & steamship V-wakes (kind=0.25)
		POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	}
}

void fragment() {
	float phase = clamp(v_custom.x, 0.0, 1.0);
	float kind = v_custom.y;
	float seed = v_custom.z;
	float a_mul = v_custom.w * fx_opacity;

	if (kind < 0.15) {
		// Kind 0.0: Curved rolling coastal surf wave-crest ribbon (UV.x along wave width, UV.y front-to-back)
		float x_c = v_uv.x * 2.0 - 1.0;
		float arch = max(1.0 - x_c * x_c, 0.0);
		// Natural crescent curvature so wave bows smoothly into bays & wraps around headlands
		float y_curved = v_uv.y - (1.0 - arch) * 0.28;
		float n_foam = noise2d(vec2(v_uv.x * 8.5 + seed * 11.3, v_uv.y * 5.5 - time_sec * 0.85)) * 0.60
					 + noise2d(vec2(v_uv.x * 19.0 - seed * 5.1, v_uv.y * 14.0)) * 0.40;
		// Luminous breaking whitewater crest + frothy turquoise-white lacy trailing sheet
		float lead_crest = exp(-pow((y_curved - 0.26) / 0.11, 2.0));
		float secondary_curl = exp(-pow((y_curved - 0.50) / 0.10, 2.0)) * 0.42 * smoothstep(0.32, 0.72, n_foam);
		float trail_lace = smoothstep(0.18, 0.40, y_curved) * (1.0 - smoothstep(0.46, 0.90, y_curved)) * smoothstep(0.34, 0.76, n_foam);
		float edge_fade = smoothstep(0.0, 0.44, arch);
		float life = smoothstep(0.0, 0.22, phase) * (1.0 - smoothstep(0.62, 1.0, phase));
		float alpha = clamp((lead_crest * (0.68 + 0.24 * n_foam) + secondary_curl * 0.75 + trail_lace * 0.55) * edge_fade * life * a_mul * 0.24, 0.0, 0.26);
		if (alpha < 0.015) {
			discard;
		}
		ALBEDO = mix(vec3(0.72, 0.84, 0.88), vec3(0.88, 0.93, 0.95), clamp(lead_crest * 1.05 + secondary_curl * 0.4, 0.0, 1.0));
		ALPHA = alpha;
	} else if (kind < 0.60) {
		// Kind 0.25: Steamship twin V-wake + propeller foam trail (UV.y=0 stern -> UV.y=1 far wake)
		float x_c = abs(v_uv.x * 2.0 - 1.0);
		float v_arm_x = mix(0.14, 0.78, v_uv.y);
		float v_arms = exp(-pow((x_c - v_arm_x) / 0.13, 2.0)) * (1.0 - v_uv.y * 0.55);
		float prop_churn = exp(-pow(x_c / 0.20, 2.0)) * exp(-v_uv.y * 2.2) * 0.75;
		float n_wake = noise2d(vec2(v_uv.x * 10.0 + seed * 7.1, v_uv.y * 12.0 - time_sec * 1.6));
		float end_fade = smoothstep(0.0, 0.14, v_uv.y) * (1.0 - smoothstep(0.55, 1.0, v_uv.y));
		float life = smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(0.60, 1.0, phase));
		float alpha = clamp((v_arms + prop_churn) * (0.58 + 0.42 * n_wake) * end_fade * life * a_mul, 0.0, 0.82);
		if (alpha < 0.015) {
			discard;
		}
		ALBEDO = mix(vec3(0.76, 0.91, 0.96), vec3(0.97, 0.99, 1.0), clamp(v_arms + prop_churn * 0.7, 0.0, 1.0));
		ALPHA = alpha;
	} else if (kind < 1.5) {
		// Kind 1.0: Feathered breaking headland & breakwater sea-spray mist plume
		vec2 d = v_uv * 2.0 - 1.0;
		float r2 = dot(d, d);
		if (r2 > 1.0) {
			discard;
		}
		float puff_n = noise2d(v_uv * 5.2 + vec2(seed * 9.7, time_sec * 0.55)) * 0.65
					 + noise2d(v_uv * 11.0 - vec2(seed * 3.3, time_sec * 0.9)) * 0.35;
		float radial = pow(max(1.0 - r2, 0.0), 1.65) * (0.58 + 0.52 * puff_n);
		float life = sin(phase * 3.14159265);
		float alpha = clamp(radial * life * a_mul * 0.48, 0.0, 0.36);
		if (alpha < 0.015) {
			discard;
		}
		ALBEDO = mix(vec3(0.82, 0.93, 0.97), vec3(0.99, 0.995, 1.0), radial);
		ALPHA = alpha;
	} else {
		// Kind 2.0: Subtle realistic sunlit water ripple glint (NO cartoonish 4-point star dots!)
		vec2 d = abs(v_uv * 2.0 - 1.0);
		float core = exp(-dot(d, d) * 16.0);
		float soft_ray = exp(-d.x * 16.0) * exp(-d.y * 5.5) * 0.35;
		float twinkle = pow(sin(phase * 3.14159265), 2.2);
		float alpha = clamp((core * 0.65 + soft_ray) * twinkle * a_mul * 0.22, 0.0, 0.24);
		if (alpha < 0.02) {
			discard;
		}
		ALBEDO = vec3(0.92, 0.90, 0.82);
		ALPHA = alpha;
	}
}

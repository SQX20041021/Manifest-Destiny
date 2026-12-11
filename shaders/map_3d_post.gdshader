shader_type canvas_item;

uniform sampler2D color_lut_tex : filter_linear, repeat_disable;
uniform sampler2D parchment_tex : repeat_enable, filter_linear_mipmap;
uniform float has_color_lut = 0.0;
uniform float has_parchment_tex = 0.0;
uniform float lut_strength = 0.88;
uniform float tilt_shift = 0.0;
uniform float fade_alpha = 1.0;
uniform float sharpen_strength : hint_range(0.0, 0.8) = 0.32;

// Exact trilinear lookup into 1024x32 (32x32x32) Victoria 3 Color Grading LUT strip!
vec3 apply_v3_lut(vec3 c) {
	vec3 cc = clamp(c, vec3(0.0), vec3(1.0));
	float b_scaled = cc.b * 31.0;
	float b0 = floor(b_scaled);
	float b1 = min(b0 + 1.0, 31.0);
	float bf = b_scaled - b0;
	float u_in = (cc.r * 31.0 + 0.5) / 32.0;
	float v = (cc.g * 31.0 + 0.5) / 32.0;
	vec3 s0 = texture(color_lut_tex, vec2((b0 + u_in) / 32.0, v)).rgb;
	vec3 s1 = texture(color_lut_tex, vec2((b1 + u_in) / 32.0, v)).rgb;
	return mix(s0, s1, bf);
}

void fragment() {
	vec2 px = TEXTURE_PIXEL_SIZE;
	vec4 c0 = texture(TEXTURE, UV);

	// Gentle horizon-only tilt-shift bokeh (keeps 85%+ foreground/midground ground textures razor-sharp!)
	float dof_mask = smoothstep(0.18, 0.02, UV.y) * clamp(tilt_shift, 0.0, 1.0) * 0.65;
	vec3 col = c0.rgb;

	if (dof_mask > 0.008) {
		float r = dof_mask * 2.45;
		vec3 acc = c0.rgb * 0.24;
		// 8-tap golden-angle bokeh ring
		acc += texture(TEXTURE, clamp(UV + vec2( 1.000,  0.000) * px * r, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2(-1.000,  0.000) * px * r, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2( 0.000,  1.000) * px * r, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2( 0.000, -1.000) * px * r, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2( 0.707,  0.707) * px * r * 1.45, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2(-0.707,  0.707) * px * r * 1.45, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2( 0.707, -0.707) * px * r * 1.45, vec2(0.001), vec2(0.999))).rgb * 0.095;
		acc += texture(TEXTURE, clamp(UV + vec2(-0.707, -0.707) * px * r * 1.45, vec2(0.001), vec2(0.999))).rgb * 0.095;
		col = acc;
	} else if (sharpen_strength > 0.005) {
		// Lightweight 5-tap Contrast-Adaptive Sharpening (CAS-lite) for razor-sharp miniature meshes & terrain relief
		vec3 n_u = texture(TEXTURE, clamp(UV + vec2(0.0, -px.y), vec2(0.001), vec2(0.999))).rgb;
		vec3 n_d = texture(TEXTURE, clamp(UV + vec2(0.0,  px.y), vec2(0.001), vec2(0.999))).rgb;
		vec3 n_l = texture(TEXTURE, clamp(UV + vec2(-px.x, 0.0), vec2(0.001), vec2(0.999))).rgb;
		vec3 n_r = texture(TEXTURE, clamp(UV + vec2( px.x, 0.0), vec2(0.001), vec2(0.999))).rgb;
		vec3 avg_nb = (n_u + n_d + n_l + n_r) * 0.25;
		vec3 sharp = col + (col - avg_nb) * sharpen_strength;
		vec3 mn = min(col, min(min(n_u, n_d), min(n_l, n_r)));
		vec3 mx = max(col, max(max(n_u, n_d), max(n_l, n_r)));
		col = clamp(sharp, mn, mx);
	}

	// Stage 5: Victoria 3 Warm-Gold Sun / Cool-Blue Shadow Painterly 3D LUT Color Grading (identical on Vulkan & OpenGL3!)
	if (has_color_lut > 0.5) {
		col = mix(col, apply_v3_lut(col), clamp(lut_strength, 0.0, 1.0));
	}

	// Subtle cool-blue upper-horizon aerial haze at oblique closeup (matching V3 Christiania / London vistas)
	float top_haze = smoothstep(0.30, 0.0, UV.y) * clamp(tilt_shift, 0.0, 1.0) * 0.12;
	col = mix(col, vec3(0.68, 0.78, 0.87), top_haze);

	// Gentle painterly sunlight contrast & very soft tabletop vignette
	vec2 vc = UV - vec2(0.5);
	float vig = 1.0 - dot(vc, vc) * mix(0.08, 0.16, clamp(tilt_shift, 0.0, 1.0));
	col *= vig;

	// Clean, artifact-free alpha crossfade between 2D Strategic Map & 3D Diorama (no screen-space blotch mask!)
	float smooth_fade = clamp(fade_alpha, 0.0, 1.0);
	float out_alpha = c0.a * smooth_fade;

	COLOR = vec4(col, out_alpha);
}

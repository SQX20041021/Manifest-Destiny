shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx;

// True Depth-Based Optical Transparent Ocean Shader (Victoria 3 Ultra-Closeup Standard):
// - Reconstructs exact geometric water depth from opaque submerged terrain & 3D reef boulders
// - Refracts submerged seabed rocks, sandbars & bridge/port pilings through animated wave normals
// - Beer-Lambert optical transmittance reveals submerged rocky reefs clearly in coastal shallows
// - Animated sunlit underwater caustics + automatic depth-hugging lacy coastal & reef surf foam

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D bathymetry_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D noise_lut_tex : repeat_enable, filter_linear;

uniform float has_bathy_tex = 0.0;
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float zoom_level = 24.0;
uniform float water_level = -0.22;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P1/P2 Tunable Bay Micro-Ripple, Turquoise Shoals, Coastal Surf, Oblique Specular, Cloud Shadow & Depth Fog Controls ---
uniform float bay_ripple_strength : hint_range(0.5, 2.2) = 1.45;
uniform float water_specular_glint : hint_range(0.5, 2.2) = 1.52;
uniform float water_roughness_base : hint_range(0.01, 0.12) = 0.020;
uniform float ocean_shoal_brightness : hint_range(0.5, 1.8) = 1.18;
uniform float coast_surf_strength : hint_range(0.0, 2.0) = 1.25;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_world_pos;
varying vec2 v_tuv;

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
	return textureLod(noise_lut_tex, (i + f + 0.5) * (1.0 / 256.0), 0.0).r;
}

vec2 noise2d_grad(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * (3.0 - 2.0 * f);
	vec2 du = 6.0 * f * (1.0 - f);
	vec4 c4 = texelFetch(noise_lut_tex, ivec2(i) & ivec2(255), 0);
	float k1 = c4.g - c4.r;
	float k2 = c4.b - c4.r;
	float k3 = c4.r - c4.g - c4.b + c4.a;
	return du * vec2(k1 + k3 * u.y, k2 + k3 * u.x);
}

float get_linear_depth(vec2 suv, mat4 inv_proj) {
	float raw_d = texture(depth_tex, suv).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d * 2.0 - 1.0);
#else
	vec3 ndc = vec3(suv * 2.0 - 1.0, raw_d);
#endif
	vec4 vp = inv_proj * vec4(ndc, 1.0);
	return -vp.z / max(vp.w, 1e-6);
}

void eval_ocean_waves(vec2 wp, float t, float dist, float wind_patch, out vec2 grad, out float crest) {
	// 2.6x higher micro-scale wave density so coastal peninsulas read as grand continents, NEVER small mud ponds!
	float warp_lo = (noise2d(wp * 0.14 + vec2(t * 0.028, -t * 0.020)) - 0.5) * 2.8;
	float warp_hi = (noise2d(wp * 0.58 + vec2(-t * 0.042, t * 0.032)) - 0.5) * 1.1;
	float warp = warp_lo + warp_hi;
	float chop_scale = mix(0.68, 1.12, wind_patch);

	float lod_mid = 1.0 - smoothstep(130.0, 440.0, dist);
	float lod_near = 1.0 - smoothstep(32.0, 155.0, dist);
	float lod_ultra = 1.0 - smoothstep(12.0, 62.0, dist);

	vec2 g = noise2d_grad(wp * 0.72 + vec2(t * 0.06, t * 0.042)) * 0.064;
	float cr = 0.0;

	vec2 d1 = vec2(0.86, 0.51);
	float ph1 = dot(d1, wp) * 1.32 + t * 0.82 + warp * 1.3;
	float s1 = sin(ph1);
	g += d1 * cos(ph1) * (0.58 + 0.42 * s1) * 0.076;
	cr += max(0.0, s1) * 0.24;

	vec2 d2 = vec2(-0.54, 0.84);
	float ph2 = dot(d2, wp) * 1.98 - t * 0.68 + warp * 1.4 + 1.9;
	float s2 = sin(ph2);
	g += d2 * cos(ph2) * (0.58 + 0.42 * s2) * 0.066;
	cr += max(0.0, s2) * 0.20;

	if (lod_mid > 0.01) {
		vec2 d3 = vec2(0.92, -0.39);
		float ph3 = dot(d3, wp) * 3.95 + t * 1.18 + warp * 1.8 + 3.4;
		float s3 = sin(ph3);
		g += d3 * cos(ph3) * (0.54 + 0.46 * s3) * (0.088 * lod_mid * chop_scale);
		cr += max(0.0, s3) * 0.24 * lod_mid;

		vec2 d4 = vec2(0.32, 0.95);
		float ph4 = dot(d4, wp) * 6.35 - t * 1.42 + warp * 2.0 + 5.1;
		float s4 = sin(ph4);
		g += d4 * cos(ph4) * (0.54 + 0.46 * s4) * (0.076 * lod_mid * chop_scale);
		cr += max(0.0, s4) * 0.20 * lod_mid;

		g += noise2d_grad(wp * 2.95 + vec2(t * 0.14, -t * 0.11)) * (0.095 * lod_mid * chop_scale);
	}

	if (lod_near > 0.01) {
		vec2 d5 = vec2(-0.81, -0.58);
		float ph5 = dot(d5, wp) * 13.5 + t * 1.95 + warp * 2.2;
		g += d5 * cos(ph5) * (0.082 * lod_near * chop_scale * bay_ripple_strength);
		g += noise2d_grad(wp * 9.0 + vec2(t * 0.24, -t * 0.18)) * (0.135 * lod_near * chop_scale * bay_ripple_strength);
		g += noise2d_grad(wp * 20.5 + vec2(-t * 0.22, t * 0.19)) * (0.125 * lod_near * chop_scale * bay_ripple_strength);
		// Crisp high-frequency bay/harbor capillary breeze ripples catching grazing sunlight even in calm coves!
		vec2 d_cap = vec2(0.46, -0.89);
		float ph_cap = dot(d_cap, wp) * 28.0 - t * 2.4 + warp * 1.6;
		vec2 d_cap2 = vec2(0.91, 0.41);
		float ph_cap2 = dot(d_cap2, wp) * 38.0 + t * 2.7 - warp * 1.2;
		g += d_cap * cos(ph_cap) * (0.088 * lod_near * bay_ripple_strength);
		g += d_cap2 * cos(ph_cap2) * (0.068 * lod_near * bay_ripple_strength);
		g += noise2d_grad(wp * 32.0 + vec2(t * 0.28, t * 0.21)) * (0.140 * lod_near * bay_ripple_strength);
	}
	if (lod_ultra > 0.01) {
		g += noise2d_grad(wp * 54.0 + vec2(-t * 0.30, t * 0.24)) * (0.135 * lod_ultra * bay_ripple_strength);
	}

	grad = g;
	crest = clamp(cr * chop_scale, 0.0, 1.0);
}

void vertex() {
	vec4 wp4 = MODEL_MATRIX * vec4(VERTEX, 1.0);
	wp4.y = water_level;
	VERTEX = (inverse(MODEL_MATRIX) * wp4).xyz;
	v_world_pos = wp4.xyz;
	v_tuv = vec2(wp4.x / world_base_w, (wp4.z - world_base_y) / world_base_h);
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 uv = vec2(fract(v_tuv.x), clamp(v_tuv.y, 0.0005, 0.9995));
	float dist = length(v_world_pos - cam_world_pos);
	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);

	// Exact geometric water depth relative to submerged seabed terrain + 3D coastal/reef rocks!
	float scene_z = get_linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_z = -VERTEX.z;
	float eye_depth = max(scene_z - water_z, 0.0);
	if (eye_depth <= 0.001) {
		discard;
	}
	float vert_depth = eye_depth * clamp(V.y, 0.30, 1.0);

	float world_lat = 79.453125 * (1.0 - 2.0 * uv.y);
	float real_lat = world_lat + 10.0;
	float lat = abs(real_lat);
	float lon = -180.0 + 360.0 * uv.x;
	float signed_winter = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_winter = smoothstep(-0.10, 0.86, signed_winter);
	float north_sea_mood = smoothstep(42.0, 54.0, lat);
	float gulf_warm = smoothstep(-14.0, -4.0, lon) * (1.0 - smoothstep(10.0, 22.0, lon))
					* smoothstep(38.0, 48.0, real_lat) * (1.0 - smoothstep(56.0, 64.0, real_lat));

	vec3 bathy_dat = (has_bathy_tex > 0.5) ? texture(bathymetry_tex, uv).rgb : vec3(clamp(vert_depth * 1.4, 0.0, 1.0), 0.72, 0.0);
	float bathy_depth = bathy_dat.r;
	float wave_exposure = bathy_dat.g;
	float estuary_plume = bathy_dat.b;

	float basin_var = noise2d(wp * 0.010 + vec2(12.3, 4.9));
	float bathy_macro = noise2d(wp * 0.032 + vec2(4.1, 7.3)) * 0.62 + noise2d(wp * 0.095 + vec2(15.7, 2.9)) * 0.38;
	float bathy_shoal = noise2d(wp * 0.42 + vec2(9.2, 18.6)) * 0.62 + noise2d(wp * 1.45) * 0.38;
	float wind_patch = smoothstep(0.20, 0.80, noise2d(wp * 0.024 + vec2(time_sec * 0.008, 3.7)) * 0.62 + noise2d(wp * 0.068) * 0.38);

	vec2 wave_grad = vec2(0.0);
	float wave_crest = 0.0;
	// Calm silky open-ocean waves vs crisp lively bay/cove capillary ripples (eliminates noisy chalky grain across open ocean!)
	float open_sea_calm = mix(1.0, 0.34, smoothstep(0.10, 0.42, bathy_depth));
	float shallow_calm = mix(0.84, 1.0, smoothstep(0.01, 0.16, vert_depth));
	eval_ocean_waves(wp, time_sec, dist, mix(0.36, 0.96, wind_patch) * mix(0.75, 1.0, wave_exposure) * shallow_calm * open_sea_calm, wave_grad, wave_crest);
	float graze_damp = mix(0.45, 0.92, clamp(V.y * 1.45, 0.0, 1.0)) * mix(1.0, 0.55, smoothstep(0.14, 0.48, bathy_depth));
	wave_grad *= graze_damp;
	vec3 ocean_n = normalize(vec3(-wave_grad.x, 1.0, -wave_grad.y));

	// Safe wave-normal screen-space refraction showing submerged seabed reefs & boulders!
	float refract_lod = 1.0 - smoothstep(45.0, 150.0, dist);
	float refract_str = clamp(vert_depth * 0.024, 0.0, 0.011) * refract_lod;
	vec2 ref_uv = clamp(SCREEN_UV + ocean_n.xz * refract_str, vec2(0.002), vec2(0.998));
	float ref_scene_z = get_linear_depth(ref_uv, INV_PROJECTION_MATRIX);
	float ref_eye_depth = ref_scene_z - water_z;
	vec2 safe_uv = (ref_eye_depth > 0.010) ? ref_uv : SCREEN_UV;
	float safe_vert_depth = (ref_eye_depth > 0.010) ? (ref_eye_depth * clamp(V.y, 0.30, 1.0)) : vert_depth;

	// Sample actual rendered underwater seabed & 3D reef boulders underneath the water surface!
	vec3 seabed_col = texture(screen_tex, safe_uv).rgb;

	// Calm subtle sunlit underwater caustics shimmering gently across submerged shallow reefs!
	float caustic_lod = 1.0 - smoothstep(22.0, 95.0, dist);
	float caustic_zone = (1.0 - smoothstep(0.03, 0.34, safe_vert_depth)) * smoothstep(0.008, 0.040, safe_vert_depth) * caustic_lod;
	if (caustic_zone > 0.01) {
		float c_a = noise2d(wp * 5.8 + vec2(time_sec * 0.30, -time_sec * 0.22));
		float c_b = noise2d(wp * 10.2 - vec2(time_sec * 0.24, time_sec * 0.28));
		float caust = pow(clamp(c_a * c_b * 1.35, 0.0, 1.0), 2.5);
		seabed_col += vec3(0.07, 0.13, 0.11) * caust * caustic_zone * 0.26;
	}

	// Rich Victoria 3 maritime slate-cerulean ocean transitioning seamlessly into calm coastal bays & river estuaries!
	float riv_mouth_m = smoothstep(0.14, 0.68, texture(water_tex, uv).a);
	float calm_shoal = mix(0.40, 0.66, bathy_shoal);
	vec3 abyss_sea = mix(vec3(0.015, 0.054, 0.100), vec3(0.024, 0.072, 0.124), basin_var * 0.45 + bathy_macro * 0.35 + wind_patch * 0.20);
	vec3 mid_sea = mix(vec3(0.026, 0.088, 0.134), vec3(0.038, 0.112, 0.156), calm_shoal * 0.45 + (1.0 - bathy_depth) * 0.55);
	vec3 shallow_water_tint = mix(vec3(0.044, 0.126, 0.156), vec3(0.068, 0.158, 0.178), calm_shoal) * ocean_shoal_brightness;
	shallow_water_tint = mix(shallow_water_tint, vec3(0.030, 0.086, 0.128), north_sea_mood * 0.56);
	vec3 sandbar_shoal = vec3(0.076, 0.158, 0.172) * ocean_shoal_brightness;
	vec3 estuary_col = mix(vec3(0.044, 0.122, 0.150), vec3(0.030, 0.088, 0.128), north_sea_mood * 0.56);

	float shelf_shoal = 1.0 - smoothstep(0.01, 0.20, bathy_depth + (bathy_shoal - 0.5) * 0.06);
	float depth_t = smoothstep(0.03, 0.42, safe_vert_depth);
	vec3 bay_water_col = mix(shallow_water_tint, mid_sea, smoothstep(0.04, 0.26, bathy_depth) * 0.88);
	vec3 deep_water_col = mix(bay_water_col, mix(mid_sea, abyss_sea, smoothstep(0.14, 0.58, bathy_depth)), depth_t * 0.90);
	float shoal_glow = clamp((1.0 - smoothstep(0.02, 0.24, safe_vert_depth)) * 0.52 + shelf_shoal * 0.44, 0.0, 1.0) * (0.45 + 0.55 * bathy_shoal) * (1.0 - riv_mouth_m * 0.82);
	deep_water_col = mix(deep_water_col, sandbar_shoal, shoal_glow * 0.28 * (1.0 - north_sea_mood * 0.50));
	deep_water_col = mix(deep_water_col, estuary_col, clamp(estuary_plume * 0.42 + riv_mouth_m * 0.72, 0.0, 0.85));

	// Smooth physical Beer-Lambert optical clarity (subdued gently at river estuaries so bright sand never creates a seam!)
	vec3 absorption = mix(vec3(4.8, 2.55, 2.25), vec3(5.8, 3.35, 2.75), clamp(north_sea_mood * 0.45 + estuary_plume * 0.45 + riv_mouth_m * 0.55, 0.0, 1.0));
	vec3 optical_trans = exp(-safe_vert_depth * absorption * 1.68);
	vec3 sea_col = mix(deep_water_col, seabed_col * mix(vec3(0.58, 0.80, 0.84), vec3(0.84, 0.88, 0.88), optical_trans), clamp(optical_trans * mix(0.68, 0.30, riv_mouth_m), vec3(0.0), vec3(0.68)));

	// Subsurface emerald wave-crest glow
	float sss_factor = clamp(wave_crest * (0.45 + 0.55 * clamp(dot(V, -L) * 0.5 + 0.5, 0.0, 1.0)), 0.0, 1.0);
	sea_col += vec3(0.020, 0.098, 0.108) * sss_factor * (0.28 + 0.52 * (1.0 - depth_t));

	// High-latitude winter sea ice
	float sea_ice_cov = 0.0;
	float cold_sea_zone = clamp(smoothstep(50.0 + gulf_warm * 8.0, 63.0 + gulf_warm * 7.0, lat) * hemi_winter + smoothstep(70.0, 78.0, lat) * 0.55, 0.0, 1.0);
	if (cold_sea_zone > 0.04) {
		vec3 winter_slate_sea = mix(vec3(0.028, 0.072, 0.125), vec3(0.068, 0.128, 0.185), (1.0 - depth_t) * 0.65);
		sea_col = mix(sea_col, winter_slate_sea, cold_sea_zone * 0.68);
		float ice_macro = noise2d(wp * 0.85 + vec2(4.3, 11.7)) * 0.55 + noise2d(wp * 2.4 - vec2(7.1, 3.4)) * 0.45;
		float ice_crisp = noise2d(wp * 6.2 + vec2(2.7, 9.4)) * 0.60 + noise2d(wp * 14.5 - vec2(5.1, 1.8)) * 0.40;
		float ice_floe_n = ice_macro * 0.65 + ice_crisp * 0.35;
		float shore_prox = 1.0 - smoothstep(0.0, 0.32, safe_vert_depth);
		float ice_field = shore_prox * 1.15 + (1.0 - wave_exposure) * 0.18 + (ice_floe_n - 0.52) * 0.92;
		sea_ice_cov = clamp(smoothstep(0.54, 0.74, ice_field) * cold_sea_zone, 0.0, 0.96);
		vec3 ice_shelf_col = mix(vec3(0.42, 0.55, 0.70), vec3(0.86, 0.92, 0.98), smoothstep(0.30, 0.74, ice_floe_n));
		sea_col = mix(sea_col, ice_shelf_col, sea_ice_cov);
	}

	// Fresnel sky reflection & localized sunlit coastal wave sparkles (clear bright sky shimmer!)
	vec3 R = reflect(-V, ocean_n);
	float NoV = clamp(dot(ocean_n, V), 0.001, 1.0);
	float fresnel = clamp(0.032 + 0.48 * pow(max(1.0 - NoV, 0.0001), 3.5), 0.0, 0.54);
	vec3 sky_horiz = vec3(0.46, 0.58, 0.68);
	vec3 sky_zenith = vec3(0.16, 0.30, 0.48);
	vec3 sky_refl = mix(sky_horiz, sky_zenith, pow(max(clamp(R.y, 0.0, 1.0), 0.0001), 0.56));
	float refl_sun = max(dot(R, L), 0.0001);
	sky_refl += vec3(0.46, 0.39, 0.28) * pow(refl_sun, 26.0);
	sea_col = mix(sea_col, sky_refl * 0.44, fresnel * (0.24 + 0.18 * depth_t) * (1.0 - sea_ice_cov * 0.72));

	vec3 H = normalize(L + V);
	float NoH = max(dot(ocean_n, H), 0.0001);
	// Localized sparkling bay wave flecks (strictly in sunlit coastal wind pockets — never noisy snow across the open sea!)
	float sparkle_cell = noise2d(wp * 26.0 + vec2(time_sec * 0.35, -time_sec * 0.25)) * noise2d(wp * 56.0 - vec2(time_sec * 0.42, time_sec * 0.31));
	float pinpoint_sparkle = smoothstep(0.56, 0.80, sparkle_cell) * smoothstep(0.38, 0.82, wind_patch) * (1.0 - smoothstep(32.0, 120.0, dist)) * shelf_shoal;
	float sun_glitter = clamp(((pow(NoH, 48.0) * 0.10 + pow(NoH, 140.0) * 0.28 + pow(NoH, 320.0) * 0.52) * mix(0.75, 1.25, wind_patch) + pinpoint_sparkle * 0.42) * water_specular_glint, 0.0, 0.78) * (1.0 - sea_ice_cov * 0.92);

	// LACY VICTORIA 3 COASTAL SURF BREAKERS & ISLAND FOAM RINGS (visible cleanly at BOTH regional & close-up zoom!)
	float foam_zoom = smoothstep(7.0, 20.0, zoom_level);
	float foam_lod = (1.0 - smoothstep(68.0, 195.0, dist)) * foam_zoom;
	float crest_foam = 0.0;
	if (vert_depth < 0.145 && foam_lod > 0.01 && coast_surf_strength > 0.01) {
		float foam_break = smoothstep(0.14, 0.70, noise2d(wp * 3.8 + vec2(4.3, 9.7)) * 0.56 + noise2d(wp * 12.0 - vec2(3.1, 6.2)) * 0.44);
		float foam_lace = noise2d(wp * 15.0 + vec2(time_sec * 0.16, -time_sec * 0.12)) * 0.52
						+ noise2d(wp * 38.0 - vec2(time_sec * 0.22, time_sec * 0.16)) * 0.48;
		float surf_pulse = 0.62 + 0.38 * sin(vert_depth * 92.0 - time_sec * 2.2 + foam_lace * 4.2);
		float d_wob = vert_depth + (foam_lace - 0.5) * 0.022;
		// Primary feathery white surf hugging sandy coves, headlands, islands & stone piers
		float thin_kiss = smoothstep(0.001, 0.009, d_wob) * (1.0 - smoothstep(0.012, 0.056, d_wob))
						* smoothstep(0.20, 0.68, foam_lace) * (0.48 + 0.52 * foam_break) * surf_pulse;
		// Secondary rolling offshore breaker line along bay beaches & exposed islands (iconic Vic3 Hangzhou Bay / Zhoushan lace!)
		float outer_wisp = smoothstep(0.036, 0.062, d_wob) * (1.0 - smoothstep(0.075, 0.130, d_wob))
						 * pow(max(sin(vert_depth * 82.0 - time_sec * 2.0 + foam_lace * 3.2), 0.0001), 6.0)
						 * smoothstep(0.32, 0.74, foam_lace) * foam_break * mix(0.35, 0.78, wave_exposure);
		crest_foam = clamp((thin_kiss * 0.82 + outer_wisp * 0.46) * coast_surf_strength * foam_lod * (1.0 - sea_ice_cov * 0.88) * (1.0 - riv_mouth_m * 0.94), 0.0, 0.84);
	}
	sea_col = mix(sea_col, vec3(0.84, 0.90, 0.93), crest_foam * 0.66);

	// Large-scale slow drifting macro cloud shadows (10-15% max darkening) + subtle aerial depth fog (matched 1:1 to terrain!)
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp * cloud_shadow_scale + c_drift) * 0.58
					 + noise2d(wp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.28
					 + noise2d(wp * (cloud_shadow_scale * 0.45) + c_drift * 0.65 - vec2(4.2, 8.1)) * 0.14;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	sea_col *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength));

	float fog_start = clamp(length(cam_world_pos - vec3(cam_world_pos.x, 0.0, cam_world_pos.z)) * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * shader_fog_strength;
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	sea_col = mix(sea_col, fog_col, fog);

	// Crisp geometric waterline contact so restrained surf foam renders visibly right against cliffs, sea stacks & piers!
	float edge_alpha = max(smoothstep(0.0, 0.006, vert_depth), crest_foam * 0.85);

	ALBEDO = sea_col;
	METALLIC = 0.0;
	ROUGHNESS = mix(mix(water_roughness_base, water_roughness_base + 0.044, wind_patch) + crest_foam * 0.48, 0.62, sea_ice_cov);
	SPECULAR = mix(0.96, 0.30, sea_ice_cov);
	EMISSION = (sky_refl * fresnel * 0.11 + vec3(1.0, 0.96, 0.86) * sun_glitter * 0.32) * (1.0 - crest_foam * 0.70) * (1.0 - sea_ice_cov * 0.90) * (1.0 - fog * 0.85) * edge_alpha;
	ALPHA = edge_alpha;
	NORMAL = normalize((VIEW_MATRIX * vec4(ocean_n, 0.0)).xyz);
}

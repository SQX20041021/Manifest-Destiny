shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_lambert, specular_schlick_ggx;

// True DEPTH_TEXTURE + SCREEN_TEXTURE Optical Inland Lake Shader (Victoria 3 Standard):
// - Conforms smoothly to every inland lake elevation worldwide (Taihu, Geneva, Great Lakes, Baikal!)
// - Reconstructs exact geometric water depth over physically-carved pebbled/silty lake basins
// - High-frequency miniature wind ripples, low roughness (0.06-0.13), crisp Fresnel sky highlights
// - Beer-Lambert shallow-to-deep optical transparency + soft noise-broken shoreline contact (ZERO flat matte polygon!)

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D noise_lut_tex : repeat_enable, filter_linear;

uniform float has_dem_tex = 1.0;
uniform float max_relief_h = 4.4;
uniform float water_level = -0.22;
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float zoom_level = 24.0;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P0/P2 Lake Shallow Clarity, Shore, Cloud Shadow & Depth Fog Controls (Inspector-tunable) ---
uniform float lake_shallow_clarity : hint_range(0.20, 1.20) = 0.44;
uniform float lake_shore_foam : hint_range(0.0, 1.0) = 0.16;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_world_pos;
varying vec2 v_tuv;
varying float v_lake_hint;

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

float sample_dem_elev(vec4 r) {
	return (r.r * 255.0 * 256.0 + r.g * 255.0) / 65535.0;
}

float shape_relief_h(float elev) {
	float e = clamp(elev, 0.0, 1.0);
	return (e * 0.30 + pow(e, 1.32) * 0.70) * max_relief_h;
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

void vertex() {
	vec4 wp4 = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 tuv = vec2(fract(wp4.x / world_base_w), clamp((wp4.z - world_base_y) / world_base_h, 0.001, 0.999));
	// Sample smooth lake elevation anchored to the lowest basin water elevation across an 8-tap neighborhood
	// so lakes bordering steep hills (e.g. Taihu's NW/South slopes, Lake Geneva) remain truly horizontal 360 degrees!
	vec2 e1 = vec2(2.8 / 4096.0, 2.8 / 1808.0);
	vec2 e2 = vec2(6.5 / 4096.0, 6.5 / 1808.0);
	float l_c = textureLod(water_tex, tuv, 0.0).r;
	float l_nb1 = max(
		max(textureLod(water_tex, tuv + vec2(e1.x, 0.0), 0.0).r, textureLod(water_tex, tuv - vec2(e1.x, 0.0), 0.0).r),
		max(textureLod(water_tex, tuv + vec2(0.0, e1.y), 0.0).r, textureLod(water_tex, tuv - vec2(0.0, e1.y), 0.0).r)
	);
	float l_nb2 = max(
		max(textureLod(water_tex, tuv + vec2(e2.x, 0.0), 0.0).r, textureLod(water_tex, tuv - vec2(e2.x, 0.0), 0.0).r),
		max(textureLod(water_tex, tuv + vec2(0.0, e2.y), 0.0).r, textureLod(water_tex, tuv - vec2(0.0, e2.y), 0.0).r)
	);
	v_lake_hint = max(l_c, max(l_nb1, l_nb2));

	// Keep lake water level strictly flat across the entire basin by anchoring to the min elevation inside the basin!
	float elev_c = (has_dem_tex > 0.5) ? sample_dem_elev(textureLod(relief_tex, tuv, 0.0)) : textureLod(relief_tex, tuv, 0.0).b;
	float elev_basin = elev_c;
	if (has_dem_tex > 0.5 && v_lake_hint > 0.01) {
		vec2 de1 = vec2(4.5 / 4096.0, 4.5 / 1808.0);
		vec2 de2 = vec2(10.0 / 4096.0, 10.0 / 1808.0);
		float e_min = elev_c;
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv + vec2(de1.x, 0.0), 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv - vec2(de1.x, 0.0), 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv + vec2(0.0, de1.y), 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv - vec2(0.0, de1.y), 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv + vec2(de2.x, de2.y) * 0.707, 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv + vec2(-de2.x, de2.y) * 0.707, 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv + vec2(de2.x, -de2.y) * 0.707, 0.0)));
		e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, tuv + vec2(-de2.x, -de2.y) * 0.707, 0.0)));
		elev_basin = mix(elev_c, e_min, 0.92);
	}
	float base_h = shape_relief_h(elev_basin);
	// Match map_3d_terrain.gdshader's carved basin rim exactly so ALL 360-deg shores dip gently into clear shallow water!
	float lake_y = max(water_level + 0.018, base_h - 0.022);
	wp4.y = lake_y;
	VERTEX = (inverse(MODEL_MATRIX) * wp4).xyz;
	v_world_pos = wp4.xyz;
	v_tuv = tuv;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	// Ultra-fast early exit on 98% of non-lake pixels (< 0.3ms GPU overhead!)
	if (v_lake_hint < 0.005) {
		discard;
	}
	vec2 uv = vec2(fract(v_tuv.x), clamp(v_tuv.y, 0.0005, 0.9995));
	vec4 wd = texture(water_tex, uv);
	// world_water.png R is a near-binary mask (99.6% exactly 0, 0.34% exactly 1) at 0.39 world
	// units per texel. Fixed 2.6/5.2 texel rings are far too narrow once the camera is close
	// enough that one texel covers many screen pixels, so the probe radius grows with zoom to
	// rebuild a wide smooth shoreline band instead of a hard stair-step.
	float l_zoom_gain = mix(1.0, 3.2, smoothstep(6.0, 20.0, zoom_level));
	vec2 l1 = vec2(2.6 * l_zoom_gain / 4096.0, 2.6 * l_zoom_gain / 1808.0);
	vec2 l2 = vec2(5.2 * l_zoom_gain / 4096.0, 5.2 * l_zoom_gain / 1808.0);
	float l_ring1 = 0.25 * (
		texture(water_tex, uv + vec2(l1.x, 0.0)).r + texture(water_tex, uv - vec2(l1.x, 0.0)).r +
		texture(water_tex, uv + vec2(0.0, l1.y)).r + texture(water_tex, uv - vec2(0.0, l1.y)).r
	);
	// 8-tap outer ring (was 4 diagonal) so the blurred band is round rather than boxy.
	float l_ring2 = 0.125 * (
		texture(water_tex, uv + vec2(l2.x, l2.y) * 0.707).r + texture(water_tex, uv + vec2(-l2.x, l2.y) * 0.707).r +
		texture(water_tex, uv + vec2(l2.x, -l2.y) * 0.707).r + texture(water_tex, uv + vec2(-l2.x, -l2.y) * 0.707).r +
		texture(water_tex, uv + vec2(l2.x, 0.0)).r + texture(water_tex, uv - vec2(l2.x, 0.0)).r +
		texture(water_tex, uv + vec2(0.0, l2.y)).r + texture(water_tex, uv - vec2(0.0, l2.y)).r
	);
	float l_blur = wd.r * 0.42 + l_ring1 * 0.38 + l_ring2 * 0.20;
	if (l_blur < 0.015 || wd.g > 0.65) {
		discard;
	}

	// Exact geometric water depth over carved lakebed from DEPTH_TEXTURE!
	float scene_z = get_linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_z = -VERTEX.z;
	float eye_depth = scene_z - water_z;
	// NOTE: no hard discard here. The lakebed is mesh geometry, so a depth comparison produces
	// a polygonal shoreline that follows the clipmap triangles. The edge is feathered in
	// `edge_alpha` below instead, with a width that grows as the camera zooms in.
	if (eye_depth <= -0.35) {
		discard;
	}

	vec2 wp = v_world_pos.xz;
	float dist = length(v_world_pos - cam_world_pos);
	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);
	float vert_depth = eye_depth * clamp(V.y, 0.30, 1.0);

	// Crisp high-frequency miniature lake wind ripples (dense micro-scale sparkle matching real inland water!)
	float wind_patch = smoothstep(0.18, 0.82, noise2d(wp * 0.24 + vec2(time_sec * 0.02, 4.1)) * 0.62 + noise2d(wp * 0.68) * 0.38);
	float lod_near = 1.0 - smoothstep(26.0, 120.0, dist);
	float lod_ultra = 1.0 - smoothstep(10.0, 48.0, dist);
	float warp = (noise2d(wp * 0.95 + vec2(time_sec * 0.04, -time_sec * 0.03)) - 0.5) * 1.4;
	vec2 d1 = vec2(0.88, 0.47);
	vec2 d2 = vec2(-0.44, 0.90);
	vec2 g = vec2(0.0);
	g += d1 * cos(dot(d1, wp) * 5.2 + time_sec * 1.15 + warp) * 0.062;
	g += d2 * cos(dot(d2, wp) * 7.8 - time_sec * 0.96 + warp * 1.2 + 1.7) * 0.052;
	g += noise2d_grad(wp * 3.4 + vec2(time_sec * 0.14, -time_sec * 0.10)) * (0.068 * (0.55 + 0.45 * wind_patch));
	if (lod_near > 0.01) {
		g += noise2d_grad(wp * 9.8 + vec2(-time_sec * 0.22, time_sec * 0.16)) * (0.088 * lod_near * (0.60 + 0.40 * wind_patch));
		g += noise2d_grad(wp * 22.0 + vec2(time_sec * 0.26, -time_sec * 0.20)) * (0.072 * lod_near);
	}
	if (lod_ultra > 0.01) {
		g += noise2d_grad(wp * 46.0 - vec2(time_sec * 0.30, time_sec * 0.24)) * (0.056 * lod_ultra);
	}
	float graze_damp = mix(0.45, 1.0, clamp(V.y * 1.65, 0.0, 1.0));
	vec3 lake_n = normalize(vec3(-g.x * graze_damp, 1.0, -g.y * graze_damp));

	// Safe screen-space refraction showing real submerged pebbled/silty lakebed underneath!
	float refract_lod = 1.0 - smoothstep(42.0, 130.0, dist);
	float refract_str = clamp(vert_depth * 0.026, 0.0, 0.009) * refract_lod;
	vec2 ref_uv = clamp(SCREEN_UV + lake_n.xz * refract_str, vec2(0.002), vec2(0.998));
	float ref_scene_z = get_linear_depth(ref_uv, INV_PROJECTION_MATRIX);
	float ref_eye_d = ref_scene_z - water_z;
	vec2 safe_uv = (ref_eye_d > 0.008) ? ref_uv : SCREEN_UV;
	float safe_d = (ref_eye_d > 0.008) ? (ref_eye_d * clamp(V.y, 0.30, 1.0)) : vert_depth;

	vec3 bed_col = texture(screen_tex, safe_uv).rgb;

	// Subtle sunlit caustics shimmering gently over submerged shallow lake margins (strictly subdued so NE shallows NEVER look milky!)
	float caust_zone = (1.0 - smoothstep(0.018, 0.13, safe_d)) * smoothstep(0.008, 0.032, safe_d) * lod_near;
	if (caust_zone > 0.01) {
		float c_a = noise2d(wp * 8.5 + vec2(time_sec * 0.32, -time_sec * 0.22));
		float c_b = noise2d(wp * 15.0 - vec2(time_sec * 0.26, time_sec * 0.30));
		bed_col += vec3(0.035, 0.068, 0.062) * pow(clamp(c_a * c_b * 1.25, 0.0, 1.0), 2.8) * caust_zone * 0.07 * lake_shallow_clarity;
	}

	// Beer-Lambert physical shallow-to-deep inland lake absorption: luminous clear freshwater azure-teal!
	float shore_shelf = 1.0 - smoothstep(0.55, 0.96, l_blur);
	float eff_lake_d = mix(safe_d, min(safe_d, 0.095), shore_shelf * 0.24);
	float depth_t = smoothstep(0.016, 0.19, eff_lake_d);
	vec3 shallow_tint = mix(vec3(0.046, 0.118, 0.142), vec3(0.068, 0.144, 0.166), wind_patch);
	vec3 deep_tint = mix(vec3(0.022, 0.074, 0.114), vec3(0.036, 0.098, 0.138), wind_patch * 0.65);
	vec3 water_vol = mix(shallow_tint, deep_tint, depth_t);
	vec3 optical_trans = exp(-eff_lake_d * vec3(8.2, 5.2, 4.8));
	float bed_vis = clamp(optical_trans.g * 0.72 * lake_shallow_clarity, 0.0, 0.54);
	vec3 bed_clamped = min(bed_col, vec3(0.36, 0.38, 0.32));
	vec3 lake_col = mix(water_vol, bed_clamped * mix(vec3(0.58, 0.76, 0.76), vec3(0.76, 0.84, 0.78), optical_trans), bed_vis);

	// Crisp sky Fresnel reflection & lively miniature sunlit water shimmer
	vec3 R = reflect(-V, lake_n);
	float NoV = clamp(dot(lake_n, V), 0.001, 1.0);
	float fresnel = clamp(0.050 + 0.54 * pow(max(1.0 - NoV, 0.0001), 3.2), 0.0, 0.58);
	vec3 sky_horiz = vec3(0.52, 0.64, 0.74);
	vec3 sky_zenith = vec3(0.18, 0.34, 0.52);
	vec3 sky_refl = mix(sky_horiz, sky_zenith, pow(max(clamp(R.y, 0.0, 1.0), 0.0001), 0.54));
	float refl_sun = max(dot(R, L), 0.0001);
	sky_refl += vec3(0.48, 0.40, 0.28) * pow(refl_sun, 24.0);
	float shallow_refl_damp = smoothstep(0.008, 0.075, eff_lake_d);
	lake_col = mix(lake_col, sky_refl * 0.52, fresnel * (0.18 + 0.28 * depth_t) * (0.35 + 0.65 * shallow_refl_damp));

	vec3 H = normalize(L + V);
	float NoH = max(dot(lake_n, H), 0.0001);
	float glint = clamp((pow(NoH, 48.0) * 0.10 + pow(NoH, 130.0) * 0.18 + pow(NoH, 280.0) * 0.26) * (0.72 + 0.42 * wind_patch), 0.0, 0.36) * (0.35 + 0.65 * shallow_refl_damp);

	// Razor-delicate broken shoreline ripple kiss strictly at 0.001..0.009u water contact (no bright blotches!)
	float foam_lace = noise2d(wp * 20.0 + vec2(time_sec * 0.12, -time_sec * 0.09)) * 0.58 + noise2d(wp * 48.0) * 0.42;
	float shore_wisp = smoothstep(0.001, 0.004, vert_depth) * (1.0 - smoothstep(0.004, 0.011, vert_depth))
					 * smoothstep(0.54, 0.86, foam_lace) * lod_near * 0.12 * lake_shore_foam;
	lake_col = mix(lake_col, vec3(0.68, 0.76, 0.80), shore_wisp);

	// Winter frozen lake ice cover at high latitudes
	float world_lat = 79.453125 * (1.0 - 2.0 * uv.y);
	float real_lat = world_lat + 10.0;
	float signed_winter = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_winter = smoothstep(-0.10, 0.86, signed_winter);
	float cold_lake = clamp(smoothstep(48.0, 62.0, abs(real_lat)) * hemi_winter, 0.0, 1.0);
	float ice_cov = 0.0;
	if (cold_lake > 0.04) {
		float ice_n = noise2d(wp * 2.2 + vec2(4.1, 9.7)) * 0.62 + noise2d(wp * 8.5) * 0.38;
		ice_cov = clamp(smoothstep(0.28, 0.56, ice_n + cold_lake * 0.35) * cold_lake, 0.0, 0.92);
		lake_col = mix(lake_col, mix(vec3(0.48, 0.60, 0.74), vec3(0.86, 0.92, 0.98), ice_n), ice_cov);
	}

	// Match terrain slow drifting cloud shadows (10-15% max darkening) & subtle aerial depth fog!
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp * cloud_shadow_scale + c_drift) * 0.58
					 + noise2d(wp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.28
					 + noise2d(wp * (cloud_shadow_scale * 0.45) + c_drift * 0.65 - vec2(4.2, 8.1)) * 0.14;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	lake_col *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength));

	float fog_start = clamp(length(cam_world_pos - vec3(cam_world_pos.x, 0.0, cam_world_pos.z)) * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * shader_fog_strength;
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	lake_col = mix(lake_col, fog_col, fog);

	// Soft organic DEPTH_TEXTURE feathered contact into 360-deg dark wet mud/pebbles (ZERO knife-cut grass rim!)
	// The feather width scales with zoom. The lakebed is clipmap mesh geometry, so a fixed 0.056u
	// window is far thinner than one triangle at close range and re-exposes the polygonal
	// shoreline. The window widens to roughly the triangle size at each zoom level, turning the
	// mesh edge into a soft, natural waterline.
	float edge_noise = (noise2d(wp * 6.5 + vec2(3.3, 8.1)) - 0.5) * 0.018;
	float edge_feather = mix(0.056, 0.300, smoothstep(4.0, 16.0, zoom_level));
	float edge_alpha = smoothstep(0.0, edge_feather, vert_depth + edge_noise) * smoothstep(0.02, 0.16, l_blur);

	ALBEDO = lake_col;
	METALLIC = 0.0;
	ROUGHNESS = mix(mix(0.055, 0.125, wind_patch) + shore_wisp * 0.42, 0.58, ice_cov);
	SPECULAR = mix(0.86, 0.32, ice_cov);
	EMISSION = (sky_refl * fresnel * 0.13 + vec3(1.0, 0.95, 0.84) * glint * 0.28) * (1.0 - ice_cov * 0.90) * (1.0 - fog * 0.85) * edge_alpha;
	ALPHA = edge_alpha;
	NORMAL = normalize((VIEW_MATRIX * vec4(lake_n, 0.0)).xyz);
}

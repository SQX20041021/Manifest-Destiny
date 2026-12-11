shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;

// True Carved-Trough DEPTH_TEXTURE + SCREEN_TEXTURE Optical River Shader (Victoria 3 Standard):
// - Sits physically RECESSED inside the spline-carved 3D terrain river channel (zero floating ribbon!)
// - Connects unbroken all the way down into sea level at coastal estuaries (zero dead-ends or isolated U-blobs!)
// - Zero dark sticker outline: DEPTH_TEXTURE organically feathers clear shallow edges directly into carved earthen banks
// - Low roughness (0.08-0.15) with fine animated flow ripples, sky Fresnel & Beer-Lambert riverbed translucency!

uniform sampler2D depth_tex : hint_depth_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D biomes_a_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D biomes_b_tex : hint_default_black, repeat_enable, filter_linear;

uniform float has_dem_tex = 1.0;
uniform float max_relief_h = 4.4;
uniform float water_level = -0.22;
uniform float zoom_level = 2.5;
uniform float grid_step_world = 1.0;
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.533, 0.559, 0.635);
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P0 River Waterline Feathering, Flow Normals, Sandbars, Creeks & Whitewater Controls ---
uniform float river_depth_fade : hint_range(0.005, 0.12) = 0.042;
uniform float river_edge_noise : hint_range(0.0, 0.50) = 0.24;
uniform float river_flow_speed : hint_range(0.1, 2.0) = 0.72;
uniform float river_normal_strength : hint_range(0.2, 2.0) = 1.08;
uniform float river_foam_intensity : hint_range(0.0, 2.0) = 0.42;
uniform float river_sandbar_strength : hint_range(0.0, 1.5) = 0.65;
uniform float creek_bank_width : hint_range(0.0, 1.5) = 0.14;
uniform float river_bank_strength : hint_range(0.0, 1.0) = 0.92;
uniform float river_trough_depth : hint_range(0.02, 0.30) = 0.120;
uniform float river_trough_slope_softness : hint_range(0.05, 0.50) = 0.30;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec2 v_tuv;
varying vec2 v_riv_uv;
varying vec2 v_width_info;
varying vec2 v_end_t;
varying float v_bend_curv;
varying vec3 v_world_pos;
varying vec3 v_macro_normal;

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

vec2 noise2d_grad(vec2 p) {
	vec2 e = vec2(0.06, 0.0);
	float c = noise2d(p);
	return vec2((noise2d(p + e.xy) - c) / e.x, (noise2d(p + e.yx) - c) / e.x);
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

// Compute the exact recessed water surface elevation sitting INSIDE the carved 3D terrain river trough!
// TerrainInner carves the riverbed down by ~0.18-0.26u; water surface sits ~0.075u below the surrounding bank rim
// while staying cleanly ~0.10u ABOVE the carved riverbed floor, sloping smoothly down to water_level (-0.22) at estuaries!
float sample_river_surface_y(vec2 uv, float mouth_t) {
	vec2 wuv = vec2(fract(uv.x), clamp(uv.y, 0.001, 0.999));
	vec4 r = textureLod(relief_tex, wuv, 0.0);
	if (has_dem_tex > 0.5) {
		float elev = sample_dem_elev(r);
		vec4 wd = textureLod(water_tex, wuv, 0.0);
		float ridge_sharp = r.a;
		float lake_damp = 1.0 - clamp(wd.r * 1.8, 0.0, 1.0);
		float ocean_damp = 1.0 - smoothstep(0.15, 0.55, wd.g);
		float mountain_mask = smoothstep(0.06, 0.30, elev) * smoothstep(0.10, 0.46, ridge_sharp);
		float crag_lod = 1.0 - smoothstep(0.65, 2.8, grid_step_world);
		float rd = ridge_detail(wuv);
		float crag = (rd - 0.45) * 0.30 * (mountain_mask * 0.65 + ridge_sharp * 0.55) * crag_lod * lake_damp * ocean_damp;
		float base_h = shape_relief_h(elev);
		float strata_step = sin(base_h * 4.4 + rd * 2.6) * 0.042 * mountain_mask * crag_lod * lake_damp;
		float bank_rim_y = base_h + (crag + strata_step) * smoothstep(0.025, 0.09, elev);
		// Gently recessed water plane aligned 1:1 with the softened terrain alluvial bowl:
		// Sits ~0.032..0.052u below outer dry sandbar rim while staying cleanly ~0.07..0.09u ABOVE carved riverbed floor,
		// so DEPTH_TEXTURE naturally reaches 0.0 right at the glossy wet-mud shoreline (ZERO dark gap or hard seam!)
		float bowl = smoothstep(clamp(0.62 - river_trough_slope_softness * 0.46, 0.34, 0.72), 0.96, wd.a);
		float chan = bowl * bowl * (3.0 - 2.0 * bowl);
		float water_recess = (river_trough_depth * 0.28 + 0.018 * smoothstep(0.01, 0.12, elev)) * (0.35 + 0.65 * chan);
		float river_y = max(water_level + 0.004, bank_rim_y - water_recess);
		// Smoothly slope the final estuary approach right down onto OceanWater3D at water_level (-0.22) ONLY once meeting bay water,
		// so the river surface NEVER drops below dry estuary sandbars before reaching the bay!
		float coast_slope = smoothstep(0.22, 0.80, wd.g);
		river_y = mix(river_y, water_level + 0.005, coast_slope);
		// Merge smoothly into carved inland lakes at lake_surface_y!
		float lake_y = max(water_level + 0.015, base_h - 0.022);
		return mix(river_y, lake_y, smoothstep(0.14, 0.62, wd.r));
	}
	return max(0.0, shape_relief_h(r.b) * smoothstep(0.28, 0.72, r.r));
}

void vertex() {
	vec2 horiz_n = vec2(NORMAL.x, NORMAL.z);
	float half_w = UV2.y;
	float tier_t = clamp((half_w - 0.012) / 0.125, 0.0, 1.0);
	vec4 base_world = MODEL_MATRIX * vec4(VERTEX, 1.0);
	float rough_d = length(cam_world_pos - base_world.xyz);
	float dist_expand = clamp((rough_d - 220.0) * 0.00032 * (0.25 + 0.75 * tier_t), 0.0, 0.050);
	VERTEX.xz += horiz_n * (UV.x * dist_expand);

	vec4 world_raw = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 tuv = vec2(world_raw.x / world_base_w, (world_raw.z - world_base_y) / world_base_h);
	v_tuv = tuv;
	v_riv_uv = UV;
	v_width_info = UV2;
	v_end_t = COLOR.rg;
	v_bend_curv = COLOR.b;

	// Sample exact recessed river surface height along the centerline so cross-sections stay level across the channel!
	vec2 center_xz = world_raw.xz - horiz_n * (UV.x * (half_w * 1.15));
	vec2 center_tuv = vec2(center_xz.x / world_base_w, (center_xz.y - world_base_y) / world_base_h);
	float surf_c = sample_river_surface_y(center_tuv, COLOR.g);
	float surf_p = sample_river_surface_y(tuv, COLOR.g);
	// Keep river surface level across the channel while gently conforming near hillside bends
	float surf_y = mix(surf_c, max(surf_c, surf_p), 0.24);
	// For sub-pixel thin creeks (half_w < 0.048), hug just above the terrain surface so mud/sand creek-bank skirts never clip!
	float creek_t = 1.0 - smoothstep(0.018, 0.056, half_w);
	float creek_hug = creek_t * (0.011 + 0.008 * smoothstep(0.55, 1.0, abs(UV.x)));
	// Subtle adaptive lift at mid/far zoom so coarse clipmap triangles never poke through
	float far_lift = clamp(grid_step_world * 0.024 + max(rough_d - 95.0, 0.0) * 0.00024, 0.0, 0.075);
	VERTEX.y = surf_y + far_lift + creek_hug;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

	float eps = 0.65;
	float dx = eps / world_base_w;
	float dz = eps / world_base_h;
	float hx = sample_river_surface_y(tuv + vec2(dx, 0.0), COLOR.g) - sample_river_surface_y(tuv - vec2(dx, 0.0), COLOR.g);
	float hz = sample_river_surface_y(tuv + vec2(0.0, dz), COLOR.g) - sample_river_surface_y(tuv - vec2(0.0, dz), COLOR.g);
	vec3 wn = normalize(vec3(-hx / (2.0 * eps), 1.0, -hz / (2.0 * eps)));
	v_macro_normal = wn;
	NORMAL = wn;
}

void fragment() {
	vec2 uv = vec2(fract(v_tuv.x), clamp(v_tuv.y, 0.0005, 0.9995));
	vec2 wp = v_world_pos.xz;
	vec4 wd = texture(water_tex, uv);
	vec4 rel = texture(relief_tex, uv);
	vec4 ba = texture(biomes_a_tex, uv);
	vec4 bb = texture(biomes_b_tex, uv);

	float elev = has_dem_tex > 0.5 ? sample_dem_elev(rel) : rel.b;
	float water_frac = clamp(v_width_info.x, 0.10, 0.84);
	float half_w = v_width_info.y;
	float flow_dist = v_riv_uv.y;
	float abs_u = abs(v_riv_uv.x);
	float dist = length(cam_world_pos - v_world_pos);
	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);

	// Reconstruct true geometric depth inside carved 3D river channel via DEPTH_TEXTURE!
	float scene_z = get_linear_depth(SCREEN_UV, INV_PROJECTION_MATRIX);
	float water_z = -VERTEX.z;
	float eye_depth = scene_z - water_z;
	float vert_depth = max(eye_depth, 0.0) * clamp(V.y, 0.30, 1.0);
	float closeup_t = 1.0 - smoothstep(45.0, 130.0, dist);
	float big_river_t = smoothstep(0.022, 0.068, half_w);
	float creek_t = 1.0 - big_river_t;

	// Discard deep terrain occlusion on major rivers while letting gentle creek skirts drape over hills cleanly
	if (eye_depth <= -0.045 && closeup_t > 0.45 && big_river_t > 0.35) {
		discard;
	}

	// Organic multi-octave width breathing & shoreline edge wobble (breaks straight spline edges completely!)
	float width_breathe = (noise2d(wp * 0.55 + vec2(flow_dist * 0.18, 4.1)) - 0.5) * 0.24;
	float wobble = ((noise2d(wp * 2.6 + vec2(3.7, 8.1)) - 0.5) * 0.20
				 + (noise2d(wp * 8.8 + vec2(flow_dist * 0.65, 2.3)) - 0.5) * 0.15
				 + (noise2d(wp * 24.0 + vec2(4.7, -1.9)) - 0.5) * 0.09) * (0.55 + 0.90 * river_edge_noise);
	// Slightly widen creek mouth smoothly where it enters an inland lake (e.g. Taihu west creek!)
	float lake_mouth_flare = 1.0 + smoothstep(0.04, 0.42, wd.r) * creek_t * 0.75;
	float eff_water_u = clamp(water_frac * (1.02 + width_breathe + wobble) * lake_mouth_flare, 0.08, 0.94);
	float d_water = abs_u / max(eff_water_u, 0.01);

	float tier_t = clamp((half_w - 0.012) / 0.15, 0.0, 1.0);
	float dist_vis = 1.0 - smoothstep(mix(200.0, 500.0, tier_t), mix(380.0, 860.0, tier_t), dist);

	// Long-range continuous estuary transition using UV.y (flow_dist = hydrological distance to sea mouth!) + wd.g:
	float at_sea_level = 1.0 - smoothstep(water_level + 0.04, water_level + 0.34, v_world_pos.y);
	float dist_to_mouth_prox = (1.0 - smoothstep(0.0, 8.0, flow_dist)) * (0.35 + 0.65 * at_sea_level);
	float mouth_tip_prox = (1.0 - smoothstep(0.0, 0.98, v_end_t.y)) * (0.55 + 0.45 * at_sea_level);
	float estuary_t = clamp(max(max(dist_to_mouth_prox, mouth_tip_prox), smoothstep(0.06, 0.60, wd.g) * at_sea_level), 0.0, 1.0);
	float in_open_sea = smoothstep(0.62, 0.98, wd.g) * at_sea_level;
	float in_lake_merge = smoothstep(0.20, 0.70, wd.r);
	float spring_fade = mix(1.0, smoothstep(0.0, 0.42, v_end_t.x), smoothstep(0.18, 0.48, v_end_t.y));
	float mouth_fade = smoothstep(0.0, 0.18, v_end_t.y);
	float end_alpha = spring_fade * mouth_fade * (1.0 - in_open_sea) * (1.0 - in_lake_merge * 0.96);

	// --- TRUE DEPTH_TEXTURE WATERLINE FEATHERING (ZERO HARD BLACK SEAM!) ---
	// On rivers, fade water alpha smoothly to 0.0 as vert_depth approaches 0.0 right at the glossy wet-mud shoreline;
	// keep estuary mouths unbroken all the way out into open bay water!
	float ribbon_edge = 1.0 - smoothstep(0.46, 1.02, d_water);
	float bank_feather = 1.0 - smoothstep(0.44, 0.98, d_water);
	float depth_fade_w = smoothstep(0.000, max(river_depth_fade, 0.004), vert_depth + wobble * 0.008);
	float depth_edge = mix(1.0, depth_fade_w, closeup_t * mix(0.22, 0.94, big_river_t) * (1.0 - smoothstep(0.12, 0.55, wd.g) * 0.82));
	float steep_rill_fade = 1.0 - smoothstep(0.24, 0.48, 1.0 - v_macro_normal.y) * (1.0 - smoothstep(0.014, 0.044, half_w));
	float water_alpha = ribbon_edge * depth_edge * end_alpha * dist_vis * steep_rill_fade;

	// --- RIVERBANK SHOULDER: WET MUD → DAMP SAND → VEGETATION VERGE ---
	// The ribbon geometry now extends past the water edge by a width that scales with the
	// channel (RIVER_BANK_RATIO in map_3d_diorama.gd). This paints that shoulder with three
	// organic bands so the water never hard-cuts into land:
	//   band 1  wet mud      — dark, glossy, right at the waterline
	//   band 2  damp sand    — paler, matte, broken up by multi-octave noise
	//   band 3  verge        — semi-transparent, dissolving into the surrounding terrain
	// All band edges are noise-eroded so the outline reads as natural bank, not a ruled line.
	float bank_alpha = 0.0;
	float bank_mud_t = 0.0;
	float bank_sand_t = 0.0;
	float bank_grit = noise2d(wp * 14.0 + vec2(5.1, 9.7)) * 0.56 + noise2d(wp * 34.0) * 0.44;
	if (river_bank_strength > 0.01) {
		// Lateral position across the shoulder: 0 at the water edge → 1 at the ribbon's outer edge.
		float edge_u = eff_water_u;
		float shoulder = clamp((abs_u - edge_u * 0.86) / max(1.0 - edge_u * 0.86, 0.05), 0.0, 1.0);
		// Multi-octave erosion: coarse lobes shape the bank outline, fine grit breaks the edge.
		float b_lo = noise2d(wp * 1.9 + vec2(7.3, 2.9)) - 0.5;
		float b_mid = noise2d(wp * 6.4 - vec2(3.1, 8.4)) - 0.5;
		float b_hi = noise2d(wp * 17.0 + vec2(1.7, 5.2)) - 0.5;
		float b_fine = noise2d(wp * 41.0 - vec2(6.6, 3.3)) - 0.5;
		float b_erode = b_lo * 0.38 + b_mid * 0.34 + b_hi * 0.20 + b_fine * 0.12;
		float s_noise = shoulder + b_erode * (0.34 + 0.46 * river_edge_noise);
		// Band coverage (1 inside band, 0 outside), each with a soft noise-eroded boundary.
		// The mud band hugs the waterline; sand and verge are kept narrow and mostly
		// translucent so the shoulder reads as a damp margin, NEVER as a pale ruled outline.
		float mud_band = 1.0 - smoothstep(0.08, 0.34, s_noise);
		float sand_band = smoothstep(0.05, 0.24, s_noise) * (1.0 - smoothstep(0.34, 0.62, s_noise));
		float verge_band = smoothstep(0.26, 0.50, s_noise) * (1.0 - smoothstep(0.58, 0.94, s_noise));
		// Overall alpha: firm only right at the waterline, then quickly thinning out so the
		// surrounding terrain shows through the outer bands.
		float coverage = clamp(mud_band * 0.88 + sand_band * 0.52 + verge_band * 0.26, 0.0, 1.0);
		bank_mud_t = mud_band;
		bank_sand_t = sand_band;
		bank_alpha = coverage * river_bank_strength * end_alpha * dist_vis * steep_rill_fade
				   * (1.0 - smoothstep(0.10, 0.50, wd.g)) * (1.0 - in_open_sea);
	}
	float creek_bank_alpha = bank_alpha;
	float creek_mud_t = bank_mud_t;

	float total_alpha = max(water_alpha, creek_bank_alpha);
	if (total_alpha < 0.012) {
		discard;
	}

	float w_plains = ba.r;
	float w_jungle = ba.b;
	float w_desert = bb.b;
	float lon = uv.x * 360.0 - 180.0;
	float lat = 80.0 - uv.y * 158.9;
	float north_china_loess = smoothstep(95.0, 102.0, lon) * (1.0 - smoothstep(122.0, 126.0, lon))
							* smoothstep(23.5, 26.8, lat) * (1.0 - smoothstep(33.5, 37.5, lat));
	float mesopotamia_silt = smoothstep(36.5, 40.0, lon) * (1.0 - smoothstep(49.0, 52.5, lon))
						   * smoothstep(17.0, 20.0, lat) * (1.0 - smoothstep(28.0, 31.0, lat));
	float loess_yellow = clamp(north_china_loess * 0.92 + mesopotamia_silt * 0.72, 0.0, 1.0);
	float nile_basin = smoothstep(27.0, 29.5, lon) * (1.0 - smoothstep(34.5, 36.5, lon))
					 * smoothstep(-4.0, 2.0, lat) * (1.0 - smoothstep(20.5, 23.0, lat));
	float arid_alluvial = clamp(max(w_desert * 0.90, nile_basin * 0.94), 0.0, 1.0);
	float tropical_mud = clamp(w_jungle * 0.78 * (1.0 - smoothstep(0.08, 0.24, elev)), 0.0, 1.0);

	// --- DUAL-LAYER ANISOTROPIC FLOWING NORMALS (fine capillary layer + medium current wave layer!) ---
	float rapid_fac = smoothstep(0.06, 0.26, elev);
	float flow_rate = mix(0.44, 0.88, rapid_fac) * river_flow_speed;
	float profile_spd = mix(1.0, 0.50, clamp(d_water * d_water, 0.0, 1.0));
	float ph0 = fract(time_sec * flow_rate);
	float ph1 = fract(time_sec * flow_rate + 0.5);
	float flow_blend = abs(2.0 * ph0 - 1.0);
	float chevron_dist = flow_dist - clamp(d_water * d_water, 0.0, 1.2) * 0.36;

	// Layer A: medium directional current waves scrolling along river flow
	vec2 l1_0 = noise2d_grad(vec2(v_riv_uv.x * 10.5, chevron_dist * 7.8 - ph0 * 5.0 * profile_spd)) * 0.22;
	vec2 l1_1 = noise2d_grad(vec2(v_riv_uv.x * 10.5 + 5.1, chevron_dist * 7.8 - ph1 * 5.0 * profile_spd)) * 0.22;
	// Layer B: crisp high-frequency miniature current ripples moving at slightly offset speed & oblique angle
	float ph2 = fract(time_sec * flow_rate * 1.38 + 0.27);
	float ph3 = fract(time_sec * flow_rate * 1.38 + 0.77);
	float flow_blend2 = abs(2.0 * ph2 - 1.0);
	vec2 l2_0 = noise2d_grad(vec2(v_riv_uv.x * 24.0 + 3.7, chevron_dist * 18.5 - ph2 * 9.2 * profile_spd)) * 0.18
			  + noise2d_grad(vec2(v_riv_uv.x * 46.0 - 2.9, chevron_dist * 32.0 - ph2 * 13.5 * profile_spd)) * 0.11;
	vec2 l2_1 = noise2d_grad(vec2(v_riv_uv.x * 24.0 + 11.4, chevron_dist * 18.5 - ph3 * 9.2 * profile_spd)) * 0.18
			  + noise2d_grad(vec2(v_riv_uv.x * 46.0 + 6.3, chevron_dist * 32.0 - ph3 * 13.5 * profile_spd)) * 0.11;
	vec2 rgrad = (mix(l1_0, l1_1, flow_blend) + mix(l2_0, l2_1, flow_blend2)) * river_normal_strength;
	// Blend fine world-space capillary ripples near estuaries so river & sea share identical wave grain!
	rgrad += noise2d_grad(wp * 26.0 + vec2(time_sec * 0.22, -time_sec * 0.18)) * (0.09 + 0.08 * estuary_t) * river_normal_strength;
	vec3 water_n = normalize(v_macro_normal + vec3(-rgrad.x * 0.85, 0.0, -rgrad.y * 0.85));

	// True optical refraction & Beer-Lambert shallow-to-deep clarity over the carved muddy/sandy riverbed!
	float eff_depth = mix(clamp((1.0 - clamp(d_water * d_water, 0.0, 1.0)) * (0.055 + 0.115 * tier_t), 0.003, 0.19), vert_depth, closeup_t * mix(0.35, 0.80, big_river_t));
	vec2 ref_suv = clamp(SCREEN_UV + rgrad * 0.0034 * clamp(eff_depth * 6.0, 0.0, 1.0), vec2(0.002), vec2(0.998));
	vec3 under_bed = texture(screen_tex, ref_suv).rgb;

	// Clear sunlit Victoria 3 cerulean-teal rivers with natural silt/bayou regional character (never ink-black!)
	float real_lat_b = 79.453125 * (1.0 - 2.0 * uv.y) + 10.0;
	float us_humid_riv = smoothstep(-98.0, -91.0, lon) * (1.0 - smoothstep(-78.0, -72.0, lon)) * smoothstep(23.0, 29.0, real_lat_b) * (1.0 - smoothstep(38.0, 44.0, real_lat_b));
	float wet_riv = clamp(max(smoothstep(0.04, 0.38, wd.b), us_humid_riv * 0.84), 0.0, 1.0);
	vec3 deep_riv = vec3(0.040, 0.116, 0.156);
	deep_riv = mix(deep_riv, vec3(0.024, 0.064, 0.078), wet_riv * 0.85);
	deep_riv = mix(deep_riv, vec3(0.036, 0.098, 0.104), tropical_mud * 0.62);
	deep_riv = mix(deep_riv, vec3(0.044, 0.112, 0.132), arid_alluvial * 0.68);
	deep_riv = mix(deep_riv, vec3(0.096, 0.114, 0.088), loess_yellow * 0.58);
	vec3 shallow_riv = mix(vec3(0.068, 0.166, 0.192), vec3(0.118, 0.132, 0.098), loess_yellow * 0.58);
	shallow_riv = mix(shallow_riv, vec3(0.034, 0.082, 0.094), wet_riv * 0.84);
	// Clear understated rural brooks & upland streams
	vec3 creek_water_col = mix(vec3(0.046, 0.112, 0.134), vec3(0.064, 0.134, 0.148), bank_grit);
	deep_riv = mix(deep_riv, creek_water_col, creek_t * 0.72);
	shallow_riv = mix(shallow_riv, creek_water_col * 1.08, creek_t * 0.72);

	// Exact OceanWater3D coastal/estuary target palette — seamless 1:1 color transition from river mouth to bay!
	vec3 ocean_estuary_shallow = vec3(0.084, 0.218, 0.236);
	vec3 ocean_estuary_deep = vec3(0.046, 0.138, 0.184);
	float est_col_t = mix(smoothstep(0.0, 0.92, estuary_t), smoothstep(0.14, 0.68, wd.g), wet_riv * 0.92);
	shallow_riv = mix(shallow_riv, ocean_estuary_shallow, est_col_t);
	deep_riv = mix(deep_riv, ocean_estuary_deep, est_col_t);

	vec3 water_vol = mix(shallow_riv, deep_riv, smoothstep(0.014, 0.115, eff_depth));
	vec3 optical_trans = exp(-eff_depth * vec3(10.5, 7.2, 6.4));
	// Wide shallow translucency on clear rivers; keep dark murky bayou rivers & thin creeks understated without bright tan edge halos!
	float bayou_murk = 1.0 - wet_riv * 0.65;
	float edge_clear = clamp(max(optical_trans.g * mix(0.76, 0.36, smoothstep(0.012, 0.092, eff_depth)), (1.0 - bank_feather) * mix(0.84, 0.36, creek_t)) * bayou_murk, 0.0, mix(0.86, 0.42, creek_t));
	vec3 bed_tint = mix(mix(vec3(0.64, 0.76, 0.70), vec3(0.88, 0.90, 0.84), optical_trans), vec3(0.44, 0.52, 0.42), max(creek_t * 0.85, wet_riv * 0.72));
	vec3 river_col = mix(water_vol, min(under_bed, mix(vec3(1.0), vec3(0.22, 0.24, 0.18), creek_t)) * bed_tint, edge_clear);

	// --- EMERGENT DOWNSTREAM ESTUARY SANDBARS & SHALLOW SHOALS (suppressed in flooded dark bayou wetlands!) ---
	float sandbar_emerge = 0.0;
	if (river_sandbar_strength > 0.01 && wet_riv < 0.88 && (estuary_t > 0.08 || half_w > 0.145)) {
		float wide_gate = clamp(max(smoothstep(0.14, 0.27, half_w), estuary_t * smoothstep(0.09, 0.18, half_w)), 0.0, 1.0) * (1.0 - in_open_sea) * (1.0 - wet_riv * 0.94);
		// Elongated streamlined alluvial shoals aligned along flow direction, favoring off-center & inner-bend zones
		float bar_n = noise2d(vec2(v_riv_uv.x * 2.8 + 4.1, flow_dist * 0.52 + 7.3)) * 0.62
					+ noise2d(vec2(v_riv_uv.x * 6.5 - 2.4, flow_dist * 1.45)) * 0.38;
		float lat_zone = smoothstep(0.16, 0.42, d_water) * (1.0 - smoothstep(0.72, 0.94, d_water));
		float shoal_sub = smoothstep(0.50, 0.72, bar_n) * lat_zone * wide_gate * river_sandbar_strength;
		sandbar_emerge = smoothstep(0.64, 0.82, bar_n) * lat_zone * wide_gate * river_sandbar_strength * (1.0 - in_open_sea);
		vec3 shoal_tint = mix(vec3(0.145, 0.155, 0.115), vec3(0.32, 0.285, 0.212), smoothstep(0.0, 0.85, sandbar_emerge));
		river_col = mix(river_col, shoal_tint * (0.86 + 0.26 * bank_grit), clamp(shoal_sub * 0.58 + sandbar_emerge * 0.78, 0.0, 0.92));
	}

	// Luminous sunlit sky Fresnel reflection on rivers
	vec3 R = reflect(-V, water_n);
	float NoV = clamp(dot(water_n, V), 0.001, 1.0);
	float fresnel = clamp(mix(0.048, 0.062, est_col_t) + 0.54 * pow(max(1.0 - NoV, 0.0001), 2.9), 0.0, 0.64) * (1.0 - sandbar_emerge * 0.88);
	vec3 sky_horiz = mix(mix(vec3(0.42, 0.52, 0.62), vec3(0.28, 0.36, 0.44), wet_riv), vec3(0.46, 0.58, 0.68), est_col_t);
	vec3 sky_zenith = mix(mix(vec3(0.14, 0.26, 0.40), vec3(0.10, 0.18, 0.28), wet_riv), vec3(0.16, 0.30, 0.48), est_col_t);
	vec3 sky_refl = mix(sky_horiz, sky_zenith, pow(max(clamp(R.y, 0.0, 1.0), 0.0001), 0.56));
	float refl_sun = max(dot(R, L), 0.0001);
	sky_refl += vec3(0.42, 0.36, 0.26) * pow(refl_sun, 24.0);
	river_col = mix(river_col, sky_refl * mix(0.48, 0.44, est_col_t), fresnel * mix(0.38, 0.34, est_col_t) * (1.0 - loess_yellow * 0.30) * mix(1.0, 0.24, creek_t));

	vec3 H = normalize(L + V);
	float NoH = max(dot(water_n, H), 0.0001);
	float glint = clamp((pow(NoH, 42.0) * 0.12 + pow(NoH, 110.0) * 0.20 + pow(NoH, 250.0) * 0.30), 0.0, 0.44) * water_alpha * (1.0 - sandbar_emerge * 0.90) * mix(1.0, 0.16, creek_t);

	// --- DELICATE FINE-SCALE WHITEWATER RIPPLES AT SHARP RIVER BENDS & UPLAND RAPIDS (35% subtler, zero thick white stripes!) ---
	float mtn_slope = 1.0 - v_macro_normal.y;
	float streak = mix(
		noise2d(vec2(v_riv_uv.x * 16.5, chevron_dist * 10.5 - ph0 * 6.2 * profile_spd)),
		noise2d(vec2(v_riv_uv.x * 16.5 + 3.7, chevron_dist * 10.5 - ph1 * 6.2 * profile_spd)),
		flow_blend
	);
	float foam_fine = mix(
		noise2d(vec2(v_riv_uv.x * 38.0, chevron_dist * 25.0 - ph2 * 10.5 * profile_spd)),
		noise2d(vec2(v_riv_uv.x * 38.0 + 6.1, chevron_dist * 25.0 - ph3 * 10.5 * profile_spd)),
		flow_blend2
	);
	float froth_pat = smoothstep(0.56, 0.88, streak * 0.52 + foam_fine * 0.48);
	float steep_rapids = smoothstep(0.24, 0.58, rapid_fac) * smoothstep(0.05, 0.16, mtn_slope) * froth_pat * (1.0 - clamp(d_water, 0.0, 1.0) * 0.35);
	// Sharp bend delicate frothy wisps ONLY on steeper upland rivers (slow flat bayou rivers like Mississippi stay smooth & foam-free!)
	float bend_rapids = smoothstep(0.24, 0.68, v_bend_curv) * smoothstep(0.50, 0.88, streak * 0.48 + foam_fine * 0.52)
					  * (0.42 + 0.58 * smoothstep(0.28, 0.84, d_water)) * (1.0 - smoothstep(0.86, 1.02, d_water)) * big_river_t * (1.0 - estuary_t * 0.55)
					  * smoothstep(0.025, 0.13, elev) * (1.0 - wet_riv * 0.96);
	// Subtle sandbar lapping froth right around emergent estuary sandbar rims
	float bar_rim_foam = smoothstep(0.06, 0.34, sandbar_emerge) * (1.0 - smoothstep(0.42, 0.78, sandbar_emerge)) * froth_pat * 0.30;
	float total_foam = clamp((steep_rapids * 0.44 + bend_rapids * 0.34 + bar_rim_foam) * river_foam_intensity, 0.0, 0.46);
	river_col = mix(river_col, vec3(0.76, 0.82, 0.84), total_foam);

	// Winter iced high-latitude rivers
	float real_lat_r = 79.453125 * (1.0 - 2.0 * uv.y) + 10.0;
	float signed_w_r = (real_lat_r >= 0.0) ? season_winter : -season_winter;
	float hemi_w_r = smoothstep(-0.10, 0.86, signed_w_r);
	float river_winter = clamp(smoothstep(48.0, 62.0, abs(real_lat_r)) * hemi_w_r * (1.0 - smoothstep(0.32, 0.72, w_desert) * 0.72), 0.0, 1.0);
	if (river_winter > 0.04) {
		river_col = mix(river_col, mix(vec3(0.32, 0.44, 0.58), vec3(0.80, 0.88, 0.96), smoothstep(0.45, 0.92, d_water)), river_winter * 0.84);
	}

	// Composite the three-band riverbank shoulder (wet mud → damp sand → vegetation verge).
	float water_over_bank = clamp(water_alpha / max(total_alpha, 0.001), 0.0, 1.0);
	float is_creek_bank = (1.0 - water_over_bank) * step(0.005, creek_bank_alpha);
	if (is_creek_bank > 0.005) {
		// Band 1 — wet mud: dark, glossy, hugging the waterline.
		vec3 cb_wet = mix(vec3(0.052, 0.050, 0.038), vec3(0.086, 0.078, 0.056), bank_grit);
		// Band 2 — damp sand: muted and only slightly paler than the surrounding ground, so it
		// reads as a damp margin rather than a pale outline. Tinted by regional silt.
		vec3 sand_dry = mix(vec3(0.158, 0.148, 0.112), vec3(0.214, 0.198, 0.148), bank_grit);
		sand_dry = mix(sand_dry, vec3(0.226, 0.204, 0.132), loess_yellow * 0.60);
		sand_dry = mix(sand_dry, vec3(0.092, 0.098, 0.070), wet_riv * 0.70);
		sand_dry = mix(sand_dry, vec3(0.118, 0.108, 0.078), tropical_mud * 0.50);
		// Band 3 — vegetation verge: mossy green dissolving into the terrain.
		vec3 cb_moss = mix(vec3(0.070, 0.094, 0.048), vec3(0.112, 0.134, 0.066), bank_grit);
		cb_moss = mix(cb_moss, vec3(0.128, 0.132, 0.074), loess_yellow * 0.35);
		cb_moss = mix(cb_moss, vec3(0.060, 0.086, 0.054), wet_riv * 0.55);
		vec3 cb_col = mix(cb_moss, sand_dry, clamp(bank_sand_t * 1.15, 0.0, 1.0));
		cb_col = mix(cb_col, cb_wet, clamp(bank_mud_t * 1.20, 0.0, 1.0));
		if (river_winter > 0.04) {
			cb_col = mix(cb_col, vec3(0.68, 0.76, 0.84), river_winter * 0.65);
		}
		river_col = mix(cb_col, river_col, water_over_bank);
	}

	// Large-scale slow drifting cloud shadows (10-15% max darkening) & subtle aerial depth fog (matched 1:1 to terrain!)
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp * cloud_shadow_scale + c_drift) * 0.58
					 + noise2d(wp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.28
					 + noise2d(wp * (cloud_shadow_scale * 0.45) + c_drift * 0.65 - vec2(4.2, 8.1)) * 0.14;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	river_col *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength));

	float fog_start = clamp(length(cam_world_pos - vec3(cam_world_pos.x, 0.0, cam_world_pos.z)) * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * shader_fog_strength;
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	river_col = mix(river_col, fog_col, fog);

	float water_rgh = mix(mix(mix(0.075, 0.055, est_col_t), 0.14, clamp(loess_yellow * 0.70 + clamp(d_water, 0.0, 1.0) * 0.25, 0.0, 1.0)), 0.42, river_winter);
	water_rgh = mix(water_rgh, 0.22, wet_riv * (1.0 - est_col_t) * 0.85);
	water_rgh = mix(water_rgh, 0.56, total_foam * 0.82);
	water_rgh = mix(water_rgh, 0.74, sandbar_emerge * 0.85);
	// Bank roughness: wet mud is glossy (0.20), damp sand is matte (0.82), verge is rough (0.90).
	float bank_rgh = mix(0.90, 0.82, clamp(bank_sand_t * 1.15, 0.0, 1.0));
	bank_rgh = mix(bank_rgh, 0.20, clamp(bank_mud_t * 1.20, 0.0, 1.0));
	vec3 final_n = normalize(mix(v_macro_normal, water_n, water_over_bank * (1.0 - sandbar_emerge * 0.75)));

	ALBEDO = river_col;
	METALLIC = 0.0;
	ROUGHNESS = mix(bank_rgh, water_rgh, water_over_bank);
	SPECULAR = mix(mix(0.14, 0.44, creek_mud_t), mix(mix(mix(0.80, 0.34, wet_riv * (1.0 - est_col_t)), 0.90, est_col_t), 0.36, river_winter) * (1.0 - sandbar_emerge * 0.72), water_over_bank);
	EMISSION = (sky_refl * fresnel * mix(mix(0.080, 0.032, wet_riv), 0.14, est_col_t) * mix(1.0, 0.14, creek_t) + vec3(0.99, 0.94, 0.83) * glint * mix(mix(0.24, 0.09, wet_riv), 0.32, est_col_t)) * (1.0 - river_winter * 0.85) * (1.0 - total_foam * 0.75) * (1.0 - fog * 0.85) * water_alpha;
	ALPHA = total_alpha;
	NORMAL = normalize((VIEW_MATRIX * vec4(final_n, 0.0)).xyz);
}

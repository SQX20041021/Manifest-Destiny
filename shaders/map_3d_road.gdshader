shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

// Realistic Victoria 3 Variable-Width Dirt & Wagon-Rut Road Shader (matched 1:1 to Shanghai ref!):
// - Terrain-hugging GPU vertex snapping (zero floating or hill poke-through)
// - Organic world-space width swelling & pinching + widened dusty approaches at cities & bridges
// - Dual recessed dark packed-mud wagon wheel ruts (双车轮轨迹) + dusty/grassy center ridge
// - Real CC0 Ground048 PBR soil/gravel micro-texture + noise-feathered verges dissolving seamlessly into grass

uniform sampler2D relief_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D biomes_a_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D biomes_b_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D political_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D bathymetry_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D forest_mask_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D bldg_pbr_albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bldg_pbr_normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D local_riv_tex : hint_default_black, repeat_disable, filter_linear;
uniform vec4 local_mask_bounds = vec4(99999.0, 99999.0, -99999.0, -99999.0);
uniform float has_local_mask = 0.0;

uniform float has_dem_tex = 1.0;
uniform float has_bathy_tex = 0.0;
uniform float has_forest_mask_tex = 0.0;
uniform float has_bldg_pbr_tex = 1.0;
uniform float max_relief_h = 4.4;
uniform float water_level = -0.22;
uniform float grid_step_world = 0.25;
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float cold_level : hint_range(0.0, 1.0) = 0.0;
uniform float zoom_level : hint_range(1.0, 320.0) = 24.0;
uniform float lens_is_political = 1.0;
uniform float terrain_relief_contrast : hint_range(0.50, 2.00) = 1.26;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P0/P2 Slender Victoria 3 Country Road, Biome-Aware Palette (Warm-Buff Asia / Ash-Taupe Bayou), Dual Ruts, Clouds & Fog ---
uniform float road_width_scale : hint_range(0.5, 2.0) = 0.98;
uniform float road_albedo_brightness : hint_range(0.45, 1.45) = 1.00;
uniform float road_rut_depth : hint_range(0.0, 2.5) = 0.78;
uniform float road_rut_darkness : hint_range(0.0, 1.0) = 0.62;
uniform float road_rut_spacing : hint_range(0.12, 0.42) = 0.28;
uniform float road_edge_noise_strength : hint_range(0.0, 1.8) = 1.48;
uniform float road_soil_blend : hint_range(0.0, 1.0) = 0.78;
uniform float road_shoulder_lift : hint_range(0.8, 1.5) = 1.08;
uniform float river_trough_depth : hint_range(0.02, 0.30) = 0.120;
uniform float river_trough_slope_softness : hint_range(0.05, 0.50) = 0.30;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_world_pos;
varying vec3 v_macro_normal;
varying vec3 v_road_right;
varying vec3 v_road_fwd;
varying vec2 v_road_uv;
varying float v_end_fade;
varying float v_flare_w;
varying vec3 v_cloud_mul;
varying float v_fog;
varying vec3 v_fog_col;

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
	float n1 = 1.0 - sqrt(r1 * r1 + 0.018);
	float n2 = 1.0 - sqrt(r2 * r2 + 0.018);
	float n3 = 1.0 - sqrt(r3 * r3 + 0.020);
	float sig1 = n1 * n1;
	float sig2 = n2 * n2 * (0.45 + 0.55 * sig1);
	return sig1 * 0.54 + sig2 * 0.31 + n3 * n3 * 0.15;
}

float sample_dem_elev(vec4 r) {
	return (r.r * 255.0 * 256.0 + r.g * 255.0) / 65535.0;
}

vec3 sample_riv_road(vec2 wp_xz, float wd_a) {
	vec3 fb = vec3(
		smoothstep(0.30, 0.88, wd_a),
		smoothstep(0.66, 0.94, wd_a),
		clamp(smoothstep(0.42, 0.96, wd_a) * 0.78, 0.0, 1.0)
	);
	if (has_local_mask > 0.5) {
		float cx = 0.5 * (local_mask_bounds.x + local_mask_bounds.z);
		float dx = wp_xz.x - cx;
		dx -= round(dx / world_base_w) * world_base_w;
		vec2 w = vec2(cx + dx, wp_xz.y);
		vec2 span = max(local_mask_bounds.zw - local_mask_bounds.xy, vec2(0.001));
		vec2 luv = (w - local_mask_bounds.xy) / span;
		float edge_d = min(min(luv.x, 1.0 - luv.x), min(luv.y, 1.0 - luv.y));
		if (edge_d > 0.002) {
			vec3 lr = textureLod(local_riv_tex, luv, 0.0).rgb;
			return mix(fb, lr, smoothstep(0.002, 0.035, edge_d));
		}
	}
	return fb;
}

float shape_relief_h(float elev) {
	float e = clamp(elev, 0.0, 1.0);
	return (e * 0.30 + pow(e, 1.32) * 0.70) * max_relief_h;
}


float sample_road_y(vec2 uv) {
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
		float base_h = shape_relief_h(elev);
		float elev_crag_gate = smoothstep(0.025, 0.09, elev);
		float crag = 0.0;
		float strata_step = 0.0;
		if (elev_crag_gate > 0.005 && crag_lod > 0.01 && (mountain_mask > 0.01 || ridge_sharp > 0.04)) {
			float rd = ridge_detail(wuv);
			crag = (rd - 0.45) * 0.14 * (mountain_mask * 0.65 + ridge_sharp * 0.55) * crag_lod * lake_damp * ocean_damp;
			strata_step = sin(base_h * 4.4 + rd * 2.6) * 0.020 * mountain_mask * crag_lod * lake_damp;
		}
		vec2 wpos_xz_r = vec2(wuv.x * world_base_w, world_base_y + wuv.y * world_base_h);
		vec3 riv_v = sample_riv_road(wpos_xz_r, wd.a);
		float riv_bowl_v = smoothstep(0.03, 0.95, riv_v.r);
		float riv_prof_v = riv_bowl_v * riv_bowl_v * (3.0 - 2.0 * riv_bowl_v);
		float river_chan = max(riv_prof_v, riv_v.g * 0.96);
		float carve_amp = mix(0.034, 0.102, riv_v.b) * (0.72 + 0.55 * clamp(river_trough_depth / 0.12, 0.4, 1.6)) * (1.0 + 0.35 * smoothstep(0.02, 0.18, elev));
		float river_trough = river_chan * carve_amp * (1.0 - smoothstep(0.58, 0.90, wd.g)) * (1.0 - smoothstep(0.12, 0.50, wd.r));
		float bluff_lift = 0.0;
		if (r.b < 0.62 && elev < 0.24 && crag_lod > 0.01) {
			float pol_a = textureLod(political_tex, wuv, 0.0).a;
			float raw_land_v = clamp(pol_a * (1.0 - smoothstep(0.45, 0.75, wd.g)), 0.0, 1.0);
			float rim_band = smoothstep(0.36, 0.78, raw_land_v) * (1.0 - smoothstep(0.515, 0.615, r.b));
			if (rim_band > 0.005) {
				vec2 wpos_xz = wpos_xz_r;
				float c_n1 = noise2d(wpos_xz * 1.35 + vec2(3.7, 8.1));
				float c_n2 = noise2d(wpos_xz * 3.85 - vec2(5.2, 1.9));
				float c_crag = c_n1 * 0.58 + c_n2 * 0.42;
				float wave_exp_v = (has_bathy_tex > 0.5) ? textureLod(bathymetry_tex, wuv, 0.0).g : 0.65;
				float rocky_bluff_w = smoothstep(0.24, 0.70, wave_exp_v * 0.72 + (c_n1 - 0.30) * 0.68);
				float mouth_cut = 1.0 - smoothstep(0.24, 0.72, wd.a);
				bluff_lift = rim_band * smoothstep(0.20, 0.72, c_crag) * rocky_bluff_w * (1.0 - smoothstep(0.06, 0.24, elev)) * 0.22 * crag_lod * lake_damp * mouth_cut;
			}
		}
		float floor_clamp = mix(water_level + 0.050, water_level + 0.042, river_chan);
		return max(floor_clamp, base_h + (crag + strata_step) * elev_crag_gate - river_trough + bluff_lift);
	}
	return max(0.0, shape_relief_h(r.b) * smoothstep(0.28, 0.72, r.r));
}

void sample_soil_pbr(vec2 tile_uv, out vec3 alb, out vec3 nrm) {
	// Slot 3 (col=1, row=1) in 2x2 bldg_pbr atlas = CC0 Ground048 packed dirt & gravel
	vec2 f_uv = vec2(0.0625) + fract(tile_uv) * 0.875;
	vec2 a_uv = (vec2(1.0, 1.0) + f_uv) * 0.5;
	vec2 gx = dFdx(tile_uv) * (0.875 * 1024.0);
	vec2 gy = dFdy(tile_uv) * (0.875 * 1024.0);
	float lod = clamp(0.5 * log2(max(max(dot(gx, gx), dot(gy, gy)), 1.0)) - 0.55, 0.0, 4.0);
	alb = textureLod(bldg_pbr_albedo_tex, a_uv, lod).rgb;
	nrm = textureLod(bldg_pbr_normal_tex, a_uv, lod).rgb * 2.0 - 1.0;
}

void vertex() {
	vec4 wp4 = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 tuv = vec2(wp4.x / world_base_w, (wp4.z - world_base_y) / world_base_h);
	float gy = sample_road_y(tuv);
	float d_cam = length(cam_world_pos - vec3(wp4.x, gy, wp4.z));
	// Gentle adaptive vertical offset above terrain mesh so dirt roads NEVER z-fight or vanish under hillsides
	float lift = clamp(0.014 + d_cam * 0.00040 + grid_step_world * 0.045, 0.014, 0.14);
	// Slight lateral crown arch along center of road
	float across_abs = abs(UV.x * 2.0 - 1.0);
	wp4.y = gy + lift * mix(1.0, 0.65, smoothstep(0.55, 1.0, across_abs));

	// Convert world position back to local vertex space cleanly
	VERTEX = (inverse(MODEL_MATRIX) * wp4).xyz;
	v_world_pos = wp4.xyz;
	v_road_uv = UV;
	v_end_fade = COLOR.r;
	// True world-space lateral & forward road axes so recessed wagon-rut normals catch raking sunlight at EVERY heading!
	vec3 raw_r = (MODEL_MATRIX * vec4(1.0, 0.0, 0.0, 0.0)).xyz;
	vec3 raw_f = (MODEL_MATRIX * vec4(0.0, 0.0, 1.0, 0.0)).xyz;
	v_road_right = normalize(vec3(raw_r.x, 0.0, raw_r.z) + vec3(1e-5, 0.0, 0.0));
	v_road_fwd = normalize(vec3(raw_f.x, 0.0, raw_f.z) + vec3(0.0, 0.0, 1e-5));
	v_flare_w = clamp(length(raw_r), 0.20, 1.80);

	float eps = 0.55;
	float dx = eps / world_base_w;
	float dz = eps / world_base_h;
	float hx = sample_road_y(tuv + vec2(dx, 0.0)) - gy;
	float hz = sample_road_y(tuv + vec2(0.0, dz)) - gy;
	vec3 wn = normalize(vec3(-hx / eps, 1.0, -hz / eps));
	v_macro_normal = wn;
	NORMAL = vec3(0.0, 1.0, 0.0);

	// Hoist cloud shadow & aerial depth fog to vertex
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp4.xz * cloud_shadow_scale + c_drift) * 0.65
					 + noise2d(wp4.xz * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.35;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	v_cloud_mul = vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength);
	float fog_start = clamp(cam_world_pos.y * 1.48, 26.0, 520.0);
	v_fog = smoothstep(fog_start, fog_start * 3.8, d_cam) * shader_fog_strength;
	vec3 V_v = normalize(cam_world_pos - wp4.xyz);
	float sun_scatter_v = pow(max(dot(-V_v, normalize(sun_dir)), 0.0), 4.0);
	v_fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter_v * 0.42);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 map_uv = vec2(fract(wp.x / world_base_w), clamp((wp.y - world_base_y) / world_base_h, 0.001, 0.999));
	float dist = length(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);
	vec3 V = normalize(cam_world_pos - v_world_pos);

	// Hide roads submerged under open sea, lakes, or carved recessed river water channels cleanly!
	vec4 wd = texture(water_tex, map_uv);
	if (wd.g > 0.52 || wd.r > 0.55) {
		discard;
	}
	float riv_w_clip = sample_riv_road(wp, wd.a).g;
	float riv_road_fade = 1.0 - smoothstep(0.10, 0.38, riv_w_clip);
	if (riv_road_fade < 0.02) {
		discard;
	}

	// Signed lateral coordinate across road strip [-1.0 .. +1.0]
	float u_raw = v_road_uv.x * 2.0 - 1.0;

	// Sample real CC0 Ground048 packed dirt, gravel & pebble PBR EARLY so its grit drives organic dirt-noise edge erosion!
	vec3 soil_alb = vec3(0.34, 0.28, 0.19);
	vec3 soil_nrm = vec3(0.0, 0.0, 1.0);
	if (has_bldg_pbr_tex > 0.5) {
		sample_soil_pbr(wp * 2.6, soil_alb, soil_nrm);
	}
	float dirt_tex_n = clamp(dot(soil_alb, vec3(0.333)) * 1.45, 0.0, 1.0);
	float grit_n = noise2d(wp * 18.0 + vec2(1.7, 5.3)) * 0.52 + noise2d(wp * 48.0) * 0.48;

	// ORGANIC VARIABLE ROAD WIDTH + AGGRESSIVE PERLIN/DIRT NOISE EROSION (ZERO straight clip edges!)
	float w_swell = noise2d(wp * 0.58 + vec2(3.7, 9.1)) * 0.58 + noise2d(wp * 1.65 - vec2(5.2, 2.4)) * 0.42;
	float center_wander = (noise2d(wp * 0.95 + vec2(11.4, 4.3)) - 0.5) * 0.16 + (noise2d(wp * 2.8) - 0.5) * 0.06;
	float perlin_mid = noise2d(wp * 3.8 + vec2(2.4, 6.7));
	float perlin_hi = noise2d(wp * 8.2 + vec2(7.1, 13.8)) * 0.44
					+ noise2d(wp * 19.5 - vec2(3.1, 8.6)) * 0.34
					+ noise2d(wp * 42.0 + vec2(9.2, 1.4)) * 0.22;
	float edge_clod = perlin_mid * 0.30 + perlin_hi * 0.70;
	float dirt_erode_mul = mix(1.0, (0.24 + 1.12 * edge_clod) * (0.54 + 0.68 * dirt_tex_n), clamp(road_edge_noise_strength * 0.70, 0.0, 1.0));
	float u = u_raw + center_wander;
	float abs_u = abs(u);

	// Victoria 3 slender organic country lane profile: narrow roadbed safely inside quad so grass verges chew softly into both sides!
	float eff_half_w = clamp(mix(0.28, 0.48, smoothstep(0.14, 0.86, w_swell)) * road_width_scale, 0.20, 0.56);
	// Phase 1 (Stage-0 evidence): at close camera distance the ribbon reads as a highway
	// next to 20-30px buildings; narrow the visible dirt band as the camera closes in.
	eff_half_w *= mix(0.52, 1.0, smoothstep(5.0, 28.0, dist));
	float u_norm = abs_u / max(eff_half_w, 0.14);
	// Softly taper quad-edge safety gate so even strong noise never clips flat against the strip boundary
	float quad_safety = 1.0 - smoothstep(0.70, 0.96, abs(u_raw));

	// Multiplicative Perlin/Dirt noise erosion before smoothstep: grass clods & soil tufts organically chew into both edges!
	float base_profile = 1.0 - smoothstep(0.14, 0.98, u_norm);
	float eroded_field = base_profile * dirt_erode_mul + (edge_clod - 0.5) * 0.52 * road_edge_noise_strength * smoothstep(0.16, 0.88, u_norm);
	float edge_soft = smoothstep(0.20, 0.74, eroded_field) * quad_safety;

	// Victoria 3 smooth zoom & distance dissolution: calm & unobtrusive in mid-ground, tactile & legible at close-up!
	float dist_vis = 1.0 - smoothstep(38.0, 92.0, dist);
	float zoom_vis = smoothstep(13.5, 29.0, zoom_level);
	float mid_opacity = mix(0.84, 0.38, smoothstep(18.0, 56.0, dist));
	float road_alpha = clamp(edge_soft * smoothstep(0.0, 0.24, v_end_fade) * dist_vis * zoom_vis * mid_opacity * riv_road_fade, 0.0, 0.88);
	if (road_alpha < 0.022) {
		discard;
	}

	// --- SOFT LOW-CONTRAST DUAL WAGON RUTS (STRICTLY 2 TRACKS — resolved at close/medium-close zoom!) ---
	float rut_lod = 1.0 - smoothstep(26.0, 62.0, dist);
	float rut_wander = (noise2d(wp * 1.9 + vec2(2.3, 6.9)) - 0.5) * 0.075 + (perlin_hi - 0.5) * 0.045;
	float rut_gap = clamp(road_rut_spacing * eff_half_w * 1.22, 0.08, 0.26);
	float d_rut_l = abs((u - rut_wander) + rut_gap);
	float d_rut_r = abs((u - rut_wander) - rut_gap);
	float rut_grit_break = smoothstep(0.10, 0.85, noise2d(wp * 2.1 + vec2(8.7, 3.2)) * 0.46 + perlin_hi * 0.34 + dirt_tex_n * 0.20);
	float rut_w = clamp(eff_half_w * 0.245, 0.075, 0.145);
	float rut_l = exp(-pow(d_rut_l / rut_w, 2.0));
	float rut_r = exp(-pow(d_rut_r / rut_w, 2.0));
	float end_rut_damp = smoothstep(0.02, 0.34, v_end_fade);
	float wheel_rut = clamp(max(rut_l, rut_r) * (0.48 + 0.52 * rut_grit_break) * (1.0 - smoothstep(0.56, 0.92, u_norm)) * end_rut_damp * (0.35 + 0.65 * rut_lod), 0.0, 1.0);

	// Subtle trampled center crown & occasional worn grass tufts sprouting along rural lanes
	float center_crown = exp(-pow((u - rut_wander) / max(rut_gap * 0.78, 0.08), 2.0));
	float dusty_shoulder = (smoothstep(0.16, 0.52, u_norm) * (1.0 - smoothstep(0.64, 0.96, u_norm)) + center_crown * 0.72) * (1.0 - wheel_rut * 0.55);
	float grass_n = noise2d(wp * 2.8 + vec2(4.9, 12.1)) * 0.56 + noise2d(wp * 9.5) * 0.44;
	float center_grass = center_crown * smoothstep(0.44, 0.80, grass_n) * (1.0 - smoothstep(0.58, 0.86, w_swell)) * (1.0 - wheel_rut * 0.80) * end_rut_damp;

	// --- VICTORIA 3 BIOME-MATCHED DIRT LOOKS (5 regional ground materials + forest shade + terrain snowline!) ---
	vec4 rel = texture(relief_tex, map_uv);
	float elev = (has_dem_tex > 0.5) ? sample_dem_elev(rel) : rel.b;
	float slope = 1.0 - clamp(abs(v_macro_normal.y), 0.0, 1.0);
	vec4 ba = texture(biomes_a_tex, map_uv);
	vec4 bb = texture(biomes_b_tex, map_uv);
	float w_lush = clamp(ba.r + ba.g + ba.b, 0.0, 1.0);
	float w_forest = ba.g;
	float w_desert = bb.b;
	float w_mtn = bb.g;
	float real_lat = 79.453125 * (1.0 - 2.0 * map_uv.y) + 10.0;
	float lat = abs(real_lat);
	float lon = -180.0 + 360.0 * map_uv.x;
	float warm_earth = clamp(w_desert * 1.15 + smoothstep(46.0, 26.0, lat) * 0.36, 0.0, 1.0);
	float nchina_loess = smoothstep(100.0, 110.0, lon) * (1.0 - smoothstep(120.0, 127.0, lon)) * smoothstep(31.0, 37.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat));
	float us_humid_road = smoothstep(-98.0, -91.0, lon) * (1.0 - smoothstep(-78.0, -72.0, lon)) * smoothstep(26.0, 31.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat));
	float humid_road_w = clamp(max(smoothstep(0.08, 0.46, wd.b) * 0.96, max(us_humid_road * (0.76 + 0.24 * w_forest), smoothstep(0.35, 0.80, w_forest) * 0.45)) * (1.0 - w_desert) * (1.0 - nchina_loess), 0.0, 1.0);
	float rocky_w = clamp(smoothstep(0.10, 0.28, slope) * 0.85 + smoothstep(0.24, 0.48, elev) * 0.65 + w_mtn * 0.55, 0.0, 1.0) * (1.0 - w_desert * 0.70);

	// Grounded earthy palette (matches surrounding grass/soil value range instead of glowing cream-white!)
	vec3 lush_loam = vec3(0.156, 0.132, 0.088);
	vec3 dry_ochre = vec3(0.232, 0.190, 0.124);
	vec3 loess_silt = vec3(0.258, 0.210, 0.138);
	vec3 desert_sand = vec3(0.330, 0.272, 0.180);
	vec3 bayou_ash_dirt = vec3(0.118, 0.115, 0.104);
	vec3 rocky_scree = vec3(0.148, 0.142, 0.134);
	vec3 local_soil = mix(mix(dry_ochre, lush_loam, w_lush * 0.82), desert_sand, clamp(w_desert * 1.15, 0.0, 1.0));
	local_soil = mix(local_soil, loess_silt, nchina_loess * 0.65);
	local_soil = mix(local_soil, bayou_ash_dirt, humid_road_w * 0.88);
	local_soil = mix(local_soil, rocky_scree, rocky_w * 0.72);
	vec3 base_dirt = mix(mix(vec3(0.188, 0.158, 0.106), bayou_ash_dirt * 1.08, humid_road_w * 0.88), local_soil, road_soil_blend) * road_albedo_brightness;

	// Restrained sunlit track vs recessed darker dual wheel ruts & mossy/grassy verge edges that dissolve into meadow
	vec3 dusty_crown_col = base_dirt * mix(1.0, road_shoulder_lift, 0.55) * mix(vec3(1.02, 0.99, 0.90), vec3(1.12, 1.12, 1.08), humid_road_w);
	vec3 dark_rut_mud = base_dirt * mix(0.82, 0.42, road_rut_darkness) * mix(mix(vec3(0.92, 0.86, 0.76), vec3(1.00, 0.92, 0.78), warm_earth), vec3(0.78, 0.80, 0.80), humid_road_w);
	vec3 verge_scuff = mix(mix(vec3(0.074, 0.074, 0.058), vec3(0.056, 0.060, 0.048), humid_road_w), base_dirt * 0.68, clamp(w_desert * 0.85 + (1.0 - w_lush) * 0.45, 0.0, 1.0));
	vec3 tuft_grass = mix(vec3(0.076, 0.080, 0.058), vec3(0.060, 0.066, 0.050), humid_road_w);

	vec3 road_col = base_dirt * mix(vec3(0.86), soil_alb * 1.16, 0.62) * (0.86 + 0.26 * grit_n);
	road_col = mix(road_col, dusty_crown_col * mix(vec3(0.88), soil_alb * 1.14, 0.48) * (0.88 + 0.22 * grit_n), clamp(dusty_shoulder * 0.48 * (0.45 + 0.55 * rut_lod), 0.0, 0.55));
	road_col = mix(road_col, verge_scuff * (0.86 + 0.26 * grit_n), smoothstep(0.36, 0.88, u_norm) * 0.86);
	road_col = mix(road_col, dark_rut_mud * (0.84 + 0.30 * grit_n), wheel_rut * clamp(0.22 + 0.48 * road_rut_darkness, 0.0, 0.64));
	road_col = mix(road_col, tuft_grass * (0.84 + 0.30 * grit_n), center_grass * 0.52 * (1.0 - w_desert * 0.90));

	// Forest canopy dappled shade & humus integration: roads wind UNDER woods rather than glowing bright white!
	float f_cov_road = 0.0;
	if (has_forest_mask_tex > 0.5) {
		vec3 fm_r = texture(forest_mask_tex, map_uv).rgb;
		f_cov_road = clamp(fm_r.r + fm_r.g + fm_r.b, 0.0, 1.0);
		if (f_cov_road > 0.05) {
			float f_dense = smoothstep(0.06, 0.58, f_cov_road);
			float dapple = 0.62 + 0.38 * noise2d(wp * 4.8 + vec2(3.1, 7.9));
			road_col *= mix(1.0, 0.58 * dapple + 0.14, f_dense * 0.82);
			road_col = mix(road_col, vec3(0.048, 0.052, 0.026), f_dense * 0.24 * (1.0 - w_desert));
			road_alpha *= mix(1.0, 0.72, f_dense * smoothstep(20.0, 56.0, dist));
		}
	}

	// Exact climate-matched winter & alpine snowline (1:1 with map_3d_terrain.gdshader — zero false snow on Gulf-Stream Europe!)
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	float macro_sn = noise2d(map_uv * vec2(96.0, 42.0));
	float micro_sn = noise2d(wp * 0.24 + vec2(5.7, 13.1)) * 0.58 + noise2d(wp * 0.72) * 0.42;
	float dry_air_gate = 1.0 - smoothstep(0.26, 0.72, w_desert) * 0.80;
	float winter_lat_start = mix(66.0, 44.5, hemi_w) + climate_snow_lat_shift(lon, real_lat, elev, hemi_w);
	float seasonal_snow = smoothstep(winter_lat_start, winter_lat_start + 10.0, lat + (macro_sn - 0.5) * 8.5 + (micro_sn - 0.5) * 4.2) * hemi_w * dry_air_gate;
	float alpine_lat_t = smoothstep(42.5, 47.0, lat);
	float alt_snow_thresh = mix(0.765, 0.415, alpine_lat_t) - max(cold_level * 0.10, hemi_w * 0.18 * smoothstep(37.5, 46.5, lat));
	float alt_snow = smoothstep(alt_snow_thresh, alt_snow_thresh + 0.078, elev + (macro_sn - 0.5) * 0.042) * mix(0.45, 1.0, dry_air_gate);
	float final_snow = clamp(max(seasonal_snow, alt_snow) * (1.0 - smoothstep(0.30, 0.54, slope) * 0.65), 0.0, 0.96);
	if (final_snow > 0.04) {
		float snow_sun_t = clamp(dot(v_macro_normal, L) * 0.58 + 0.24, 0.0, 1.0);
		vec3 snow_shoulder = mix(vec3(0.48, 0.60, 0.80), vec3(0.84, 0.88, 0.94), smoothstep(0.16, 0.88, snow_sun_t));
		vec3 slush_rut = mix(snow_shoulder * 0.68, dark_rut_mud * 1.10, 0.45);
		road_col = mix(road_col, mix(snow_shoulder, slush_rut, wheel_rut * 0.72), final_snow * 0.88);
		road_alpha *= mix(1.0, 0.68, final_snow);
	}

	// Terrain mountain chiaroscuro (luminous sky-blue shadow bounce & warm sunlit crests — matching terrain 1:1!)
	float sun_face = clamp(dot(v_macro_normal, L), 0.0, 1.0);
	float lee_shade = (1.0 - smoothstep(0.06, 0.54, sun_face)) * smoothstep(0.05, 0.28, slope + elev * 0.30) * (1.0 - final_snow * 0.68);
	float ridge_sun_pop = smoothstep(0.40, 0.90, sun_face) * smoothstep(0.04, 0.30, elev + slope * 0.55);
	road_col = mix(road_col, road_col * vec3(0.68, 0.74, 0.84) + vec3(0.008, 0.014, 0.024), lee_shade * 0.40 * clamp(terrain_relief_contrast * 0.85, 0.5, 1.2));
	road_col *= mix(vec3(1.0), vec3(1.12, 1.07, 0.96), ridge_sun_pop * 0.38);

	// Soft desert wind-drift fade & subtle mid-zoom political tint harmony (Vic3 ApplyColorOverlay principle!)
	road_alpha *= mix(1.0, 0.72, clamp(w_desert * 1.1, 0.0, 1.0));
	float pol_fade = (1.0 - smoothstep(12.0, 22.0, zoom_level)) * lens_is_political;
	if (pol_fade > 0.01) {
		vec4 pol = texture(political_tex, map_uv);
		if (pol.a > 0.5) {
			vec3 pol_c = pol.rgb / max(pol.a, 0.02);
			road_col = mix(road_col, road_col * mix(vec3(0.76), pol_c * 1.25, 0.75), pol_fade * 0.28);
		}
	}

	// Subtle road-aligned concave normal gradient for soft worn wheel impressions (perturbed by dirt grain!)
	float rut_grad_u = -(
		((u - rut_wander + rut_gap) / max(rut_w * rut_w, 0.008)) * rut_l
		+ ((u - rut_wander - rut_gap) / max(rut_w * rut_w, 0.008)) * rut_r
	) * 0.080 * road_rut_depth * (0.55 + 0.45 * rut_grit_break) * (1.0 - smoothstep(0.60, 0.94, u_norm)) * end_rut_damp * rut_lod;
	// Orthonormalize road right/forward tangents onto terrain macro normal
	vec3 T_road = normalize(v_road_right - v_macro_normal * dot(v_road_right, v_macro_normal));
	vec3 B_road = normalize(cross(v_macro_normal, T_road));
	vec3 road_n = normalize(v_macro_normal + T_road * (soil_nrm.x * 0.46 + rut_grad_u) + B_road * (soil_nrm.y * 0.46));

	// Apply vertex-evaluated cloud shadows & aerial depth fog matching terrain 1:1
	road_col *= v_cloud_mul;
	road_col = mix(road_col, v_fog_col, v_fog);

	// Gently packed dirt sheen inside shallow wheel impressions vs matte dusty shoulders
	float wet_rut = wheel_rut * (0.35 + 0.45 * smoothstep(0.35, 0.82, grit_n)) * (1.0 - w_desert * 0.85);

	ALBEDO = road_col;
	ALPHA = road_alpha * mix(0.90, 0.97, wheel_rut);
	METALLIC = 0.0;
	ROUGHNESS = mix(0.94, 0.68, wet_rut);
	SPECULAR = mix(0.08, 0.18, wet_rut);
	NORMAL = normalize((VIEW_MATRIX * vec4(road_n, 0.0)).xyz);
}

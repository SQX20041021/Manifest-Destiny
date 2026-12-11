shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, diffuse_lambert, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

// Organic Noise-Eroded Trampled-Earth / Rammed-Dirt Junction Plaza Shader (Victoria 3 Standard):
// - Placed automatically via GPU MultiMeshInstance3D at town entrances, road crossroads, bridgeheads & harbor yards
// - Eliminates harsh X-intersections and roads stabbing abruptly into buildings/bridges
// - Shares exact terrain vertex snapping, CC0 Ground048 packed dirt PBR & local soil palette with map_3d_road.gdshader!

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

// --- P0/P1/P2 Tunable Trampled-Earth Node Plaza, Cloud Shadow & Depth Fog Controls ---
uniform float node_dirt_brightness : hint_range(0.5, 1.6) = 0.96;
uniform float node_edge_noise_strength : hint_range(0.0, 1.8) = 1.52;
uniform float node_soil_blend : hint_range(0.0, 1.0) = 0.88;
uniform float node_wear_contrast : hint_range(0.0, 1.5) = 0.74;
uniform float node_grit_sharpness : hint_range(0.4, 2.2) = 1.40;
uniform float river_trough_depth : hint_range(0.02, 0.30) = 0.120;
uniform float river_trough_slope_softness : hint_range(0.05, 0.50) = 0.30;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_world_pos;
varying vec3 v_macro_normal;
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

vec3 sample_riv_node(vec2 wp_xz, float wd_a) {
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


float sample_ground_y(vec2 uv) {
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
		float crag = (rd - 0.45) * 0.14 * (mountain_mask * 0.65 + ridge_sharp * 0.55) * crag_lod * lake_damp * ocean_damp;
		float base_h = shape_relief_h(elev);
		float strata_step = sin(base_h * 4.4 + rd * 2.6) * 0.020 * mountain_mask * crag_lod * lake_damp;
		vec2 wpos_xz = vec2(wuv.x * world_base_w, world_base_y + wuv.y * world_base_h);
		vec3 riv_v = sample_riv_node(wpos_xz, wd.a);
		float riv_bowl_v = smoothstep(0.03, 0.95, riv_v.r);
		float riv_prof_v = riv_bowl_v * riv_bowl_v * (3.0 - 2.0 * riv_bowl_v);
		float river_chan = max(riv_prof_v, riv_v.g * 0.96);
		float carve_amp = mix(0.034, 0.102, riv_v.b) * (0.72 + 0.55 * clamp(river_trough_depth / 0.12, 0.4, 1.6)) * (1.0 + 0.35 * smoothstep(0.02, 0.18, elev));
		float river_trough = river_chan * carve_amp * (1.0 - smoothstep(0.58, 0.90, wd.g)) * (1.0 - smoothstep(0.12, 0.50, wd.r));
		float pol_a = textureLod(political_tex, wuv, 0.0).a;
		float raw_land_v = clamp(pol_a * (1.0 - smoothstep(0.45, 0.75, wd.g)), 0.0, 1.0);
		float c_n1 = noise2d(wpos_xz * 1.35 + vec2(3.7, 8.1));
		float c_n2 = noise2d(wpos_xz * 3.85 - vec2(5.2, 1.9));
		float c_n3 = noise2d(wpos_xz * 9.50 + vec2(11.4, 6.2));
		float c_crag = c_n1 * 0.50 + c_n2 * 0.32 + c_n3 * 0.18;
		float wave_exp_v = (has_bathy_tex > 0.5) ? textureLod(bathymetry_tex, wuv, 0.0).g : 0.65;
		float rocky_bluff_w = smoothstep(0.24, 0.70, wave_exp_v * 0.72 + (c_n1 - 0.30) * 0.68);
		float rim_band = smoothstep(0.36, 0.78, raw_land_v) * (1.0 - smoothstep(0.515, 0.615, r.b));
		float mouth_cut = 1.0 - smoothstep(0.24, 0.72, wd.a);
		float bluff_lift = rim_band * smoothstep(0.20, 0.72, c_crag) * rocky_bluff_w * (1.0 - smoothstep(0.06, 0.24, elev)) * 0.22 * crag_lod * lake_damp * mouth_cut;
		float floor_clamp = mix(water_level + 0.050, water_level + 0.042, river_chan);
		return max(floor_clamp, base_h + (crag + strata_step) * smoothstep(0.025, 0.09, elev) - river_trough + bluff_lift);
	}
	return max(0.0, shape_relief_h(r.b) * smoothstep(0.28, 0.72, r.r));
}

void sample_soil_pbr(vec2 tile_uv, out vec3 alb, out vec3 nrm) {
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
	float gy = sample_ground_y(tuv);
	float d_cam = length(cam_world_pos - vec3(wp4.x, gy, wp4.z));
	// Sit cleanly ABOVE directional road strips (render_priority = 2 vs road = 1) so junction centers smoothly
	// cover crossing '#' / 'X' wagon ruts into directionless packed earth without z-fighting!
	float lift = clamp(0.017 + d_cam * 0.00043 + grid_step_world * 0.048, 0.017, 0.145);
	wp4.y = gy + lift;
	VERTEX = (inverse(MODEL_MATRIX) * wp4).xyz;
	v_world_pos = wp4.xyz;
	v_uv = UV;
	v_seed = hash21(floor(MODEL_MATRIX[3].xz * 5.0));

	float eps = 0.55;
	float dx = eps / world_base_w;
	float dz = eps / world_base_h;
	float hx = sample_ground_y(tuv + vec2(dx, 0.0)) - sample_ground_y(tuv - vec2(dx, 0.0));
	float hz = sample_ground_y(tuv + vec2(0.0, dz)) - sample_ground_y(tuv - vec2(0.0, dz));
	v_macro_normal = normalize(vec3(-hx / (2.0 * eps), 1.0, -hz / (2.0 * eps)));
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	vec2 wp = v_world_pos.xz;
	vec2 map_uv = vec2(fract(wp.x / world_base_w), clamp((wp.y - world_base_y) / world_base_h, 0.001, 0.999));
	float dist = length(cam_world_pos - v_world_pos);
	float dist_vis = 1.0 - smoothstep(36.0, 88.0, dist);
	float zoom_vis = smoothstep(14.5, 30.0, zoom_level);
	float mid_opacity = mix(0.84, 0.34, smoothstep(18.0, 54.0, dist));
	if (dist_vis * zoom_vis < 0.01) {
		discard;
	}

	// Never paint dusty earth plazas over open sea, lakes, or active river water channels (noise-broken so ZERO straight cut line!)
	vec4 wd = texture(water_tex, map_uv);
	float wf_noise = (noise2d(wp * 8.5 + vec2(3.1, 7.4)) - 0.5) * 0.14 + (noise2d(wp * 22.0) - 0.5) * 0.08;
	float riv_w_clip = sample_riv_node(wp, wd.a).g;
	if (wd.g > 0.48 || wd.r > 0.50 || riv_w_clip > 0.42) {
		discard;
	}
	float water_fade = (1.0 - smoothstep(0.24, 0.48, wd.g + wf_noise)) * (1.0 - smoothstep(0.28, 0.50, wd.r + wf_noise)) * (1.0 - smoothstep(0.08, 0.38, riv_w_clip + wf_noise * 0.5));

	vec2 d = v_uv * 2.0 - 1.0;
	// Organic non-circular shape distortion (irregular trampled clearing — NEVER a round or blurry mud pancake!)
	float ang = atan(d.y, d.x);
	float lobe_warp = sin(ang * 2.0 + v_seed * 6.28) * 0.12 + cos(ang * 3.0 - v_seed * 11.3) * 0.09 + sin(ang * 5.0 + v_seed * 4.1) * 0.05;
	float r = length(d) / max(0.68 + lobe_warp, 0.42);
	if (r > 1.25) {
		discard;
	}

	vec3 soil_alb = vec3(0.34, 0.28, 0.19);
	vec3 soil_nrm = vec3(0.0, 0.0, 1.0);
	if (has_bldg_pbr_tex > 0.5) {
		// Higher tile frequency gives crisp dry packed-soil pebbles & grit at street close-up!
		sample_soil_pbr(wp * 3.6, soil_alb, soil_nrm);
	}
	float dirt_tex_n = clamp(dot(soil_alb, vec3(0.333)) * 1.45, 0.0, 1.0);
	float perlin_n = noise2d(wp * 5.6 + vec2(3.7, 9.1)) * 0.42
				   + noise2d(wp * 16.0 - vec2(6.2, 2.3)) * 0.34
				   + noise2d(wp * 38.0 + vec2(11.4, 5.8)) * 0.24;
	float grit_fine = noise2d(wp * 26.0 + vec2(1.7, 5.3)) * 0.50 + noise2d(wp * 68.0 - vec2(4.2, 9.1)) * 0.50;
	float pebble_speck = smoothstep(0.64, 0.90, noise2d(wp * 46.0 + vec2(9.2, 2.7)) * 0.55 + grit_fine * 0.45);
	float dark_clod = smoothstep(0.62, 0.88, (1.0 - dirt_tex_n) * 0.55 + (1.0 - grit_fine) * 0.45);

	// Aggressive high-frequency Perlin/Dirt edge erosion + compact core (erases '#'/'X' stripe crossings without wide blurry mud blobs!)
	float core_solid = (1.0 - smoothstep(0.16, 0.46, r + (perlin_n - 0.5) * 0.18)) * (0.86 + 0.14 * dirt_tex_n);
	float base_disc = 1.0 - smoothstep(0.18, 0.92, r);
	float erode_mul = mix(1.0, (0.24 + 1.12 * perlin_n) * (0.52 + 0.72 * dirt_tex_n), clamp(node_edge_noise_strength * 0.72, 0.0, 1.0));
	float eroded = base_disc * erode_mul + (perlin_n - 0.5) * 0.44 * node_edge_noise_strength * smoothstep(0.20, 0.90, r);
	float outer_feathered = smoothstep(0.20, 0.72, eroded);
	// Phase 2: cap pad opacity lower so junctions read as worn earth (terrain shows
	// through) instead of pale slabs stamped on the landscape at close zoom.
	float pad_alpha = clamp(max(core_solid * 0.72, outer_feathered * 0.62) * water_fade * dist_vis * zoom_vis * mid_opacity, 0.0, 0.66);
	if (pad_alpha < 0.022) {
		discard;
	}

	// Directionless packed rammed-earth / gritty gravel matched 1:1 to map_3d_road.gdshader soil palette!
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
	float nchina_loess = smoothstep(100.0, 110.0, lon) * (1.0 - smoothstep(120.0, 127.0, lon)) * smoothstep(31.0, 37.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat));
	float us_humid_road = smoothstep(-98.0, -91.0, lon) * (1.0 - smoothstep(-78.0, -72.0, lon)) * smoothstep(26.0, 31.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat));
	float humid_road_w = clamp(max(smoothstep(0.08, 0.46, wd.b) * 0.96, max(us_humid_road * (0.76 + 0.24 * w_forest), smoothstep(0.35, 0.80, w_forest) * 0.45)) * (1.0 - w_desert) * (1.0 - nchina_loess), 0.0, 1.0);
	float rocky_w = clamp(smoothstep(0.10, 0.28, slope) * 0.85 + smoothstep(0.24, 0.48, elev) * 0.65 + w_mtn * 0.55, 0.0, 1.0) * (1.0 - w_desert * 0.70);

	vec3 lush_loam = vec3(0.150, 0.128, 0.086);
	vec3 dry_ochre = vec3(0.224, 0.184, 0.120);
	vec3 loess_silt = vec3(0.250, 0.204, 0.134);
	vec3 desert_sand = vec3(0.322, 0.266, 0.176);
	vec3 bayou_ash_pad = vec3(0.114, 0.110, 0.100);
	vec3 rocky_scree = vec3(0.144, 0.138, 0.130);
	vec3 local_pad = mix(mix(dry_ochre, lush_loam, w_lush * 0.82), desert_sand, clamp(w_desert * 1.15, 0.0, 1.0));
	local_pad = mix(local_pad, loess_silt, nchina_loess * 0.65);
	local_pad = mix(local_pad, bayou_ash_pad, humid_road_w * 0.88);
	local_pad = mix(local_pad, rocky_scree, rocky_w * 0.72);
	vec3 pale_rammed = mix(vec3(0.182, 0.152, 0.102), bayou_ash_pad * 1.08, humid_road_w * 0.88);
	vec3 pad_base = mix(pale_rammed, local_pad, node_soil_blend) * node_dirt_brightness;

	// High-frequency crisp gravel & cracked-earth clod micro-contrast (eliminates smooth airbrushed mud look!)
	float core_wear = (1.0 - smoothstep(0.10, 0.66, r)) * (0.45 + 0.55 * perlin_n);
	float grit_contrast = mix(1.0, 0.76 + 0.48 * grit_fine, clamp(node_grit_sharpness * 0.64, 0.0, 1.0));
	vec3 pad_col = pad_base * mix(vec3(0.84), soil_alb * 1.16, 0.48) * grit_contrast;
	pad_col = mix(pad_col, pad_col * vec3(1.14, 1.11, 1.04), pebble_speck * 0.34 * clamp(node_grit_sharpness, 0.4, 1.5));
	pad_col = mix(pad_col, pad_col * vec3(0.74, 0.70, 0.64), dark_clod * 0.32 * clamp(node_grit_sharpness, 0.4, 1.5));
	pad_col *= mix(1.02, 0.84, core_wear * 0.60 * node_wear_contrast);

	// Forest canopy dappled shade matching map_3d_road.gdshader
	if (has_forest_mask_tex > 0.5) {
		vec3 fm_p = texture(forest_mask_tex, map_uv).rgb;
		float f_cov_p = clamp(fm_p.r + fm_p.g + fm_p.b, 0.0, 1.0);
		if (f_cov_p > 0.05) {
			float f_dense = smoothstep(0.06, 0.58, f_cov_p);
			pad_col *= mix(1.0, 0.64, f_dense * 0.78);
			pad_alpha *= mix(1.0, 0.74, f_dense * smoothstep(20.0, 56.0, dist));
		}
	}

	// Exact climate-matched winter snowline (1:1 with terrain & roads)
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	float macro_sn = noise2d(map_uv * vec2(96.0, 42.0));
	float micro_sn = noise2d(wp * 0.24 + vec2(5.7, 13.1)) * 0.58 + noise2d(wp * 0.72) * 0.42;
	float dry_air_gate = 1.0 - smoothstep(0.26, 0.72, w_desert) * 0.80;
	float winter_lat_start = mix(66.0, 44.5, hemi_w) + climate_snow_lat_shift(lon, real_lat, elev, hemi_w);
	float seasonal_snow = smoothstep(winter_lat_start, winter_lat_start + 10.0, lat + (macro_sn - 0.5) * 8.5 + (micro_sn - 0.5) * 4.2) * hemi_w * dry_air_gate;
	float alpine_lat_t = smoothstep(42.5, 47.0, lat);
	// Kept in sync with map_3d_terrain.gdshader alt_snow_thresh (shared-climate refactor pending).
	float alt_snow_thresh = mix(0.765, 0.370, alpine_lat_t) - max(cold_level * 0.10, hemi_w * 0.18 * smoothstep(37.5, 46.5, lat));
	float alt_snow = smoothstep(alt_snow_thresh, alt_snow_thresh + 0.078, elev + (macro_sn - 0.5) * 0.042) * mix(0.45, 1.0, dry_air_gate);
	float final_snow = clamp(max(seasonal_snow, alt_snow) * (1.0 - smoothstep(0.30, 0.54, slope) * 0.65), 0.0, 0.96);
	if (final_snow > 0.04) {
		vec3 L_sn = normalize(sun_dir);
		float snow_sun_t = clamp(dot(v_macro_normal, L_sn) * 0.58 + 0.24, 0.0, 1.0);
		vec3 snow_pad = mix(vec3(0.48, 0.60, 0.80), vec3(0.84, 0.88, 0.94), smoothstep(0.16, 0.88, snow_sun_t));
		pad_col = mix(pad_col, snow_pad, final_snow * 0.84);
		pad_alpha *= mix(1.0, 0.68, final_snow);
	}

	// Terrain lee slope chiaroscuro with cool sky bounce (matching terrain & roads 1:1)
	vec3 L_pad = normalize(sun_dir);
	float sun_face_p = clamp(dot(v_macro_normal, L_pad), 0.0, 1.0);
	float lee_shade_p = (1.0 - smoothstep(0.06, 0.54, sun_face_p)) * smoothstep(0.05, 0.28, slope + elev * 0.30) * (1.0 - final_snow * 0.68);
	pad_col = mix(pad_col, pad_col * vec3(0.68, 0.74, 0.84) + vec3(0.008, 0.014, 0.024), lee_shade_p * 0.40 * clamp(terrain_relief_contrast * 0.85, 0.5, 1.2));
	pad_alpha *= mix(1.0, 0.72, clamp(w_desert * 1.1, 0.0, 1.0));

	// Crisp packed-gravel micro-normal relief
	vec3 T_n = normalize(cross(v_macro_normal, vec3(0.0, 0.0, 1.0)) + vec3(1e-4, 0.0, 0.0));
	vec3 B_n = normalize(cross(v_macro_normal, T_n));
	float n_g = 0.52 * node_grit_sharpness;
	vec3 pad_n = normalize(v_macro_normal + T_n * (soil_nrm.x * n_g) + B_n * (soil_nrm.y * n_g));

	// Slow drifting cloud shadows (10-15% max darkening) + subtle aerial depth fog matching terrain 1:1
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp * cloud_shadow_scale + c_drift) * 0.58
					 + noise2d(wp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.28
					 + noise2d(wp * (cloud_shadow_scale * 0.45) + c_drift * 0.65 - vec2(4.2, 8.1)) * 0.14;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	pad_col *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength));

	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);
	float fog_start = clamp(length(cam_world_pos - vec3(cam_world_pos.x, 0.0, cam_world_pos.z)) * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * shader_fog_strength;
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	pad_col = mix(pad_col, fog_col, fog);

	ALBEDO = pad_col;
	ALPHA = pad_alpha;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.92, 0.76, core_wear * 0.6);
	SPECULAR = 0.12;
	NORMAL = normalize((VIEW_MATRIX * vec4(pad_n, 0.0)).xyz);
}

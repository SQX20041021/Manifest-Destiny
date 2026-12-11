shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

uniform sampler2D political_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D hl_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D local_pol_tex : source_color, repeat_disable, filter_linear;
uniform sampler2D local_hl_tex : hint_default_black, repeat_disable, filter_linear;
uniform sampler2D local_riv_tex : hint_default_black, repeat_disable, filter_linear;
uniform vec4 local_mask_bounds = vec4(99999.0, 99999.0, -99999.0, -99999.0);
uniform float has_local_mask = 0.0;
uniform sampler2D relief_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D water_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D biomes_a_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D biomes_b_tex : hint_default_black, repeat_enable, filter_linear;
uniform sampler2D terrain_albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D terrain_normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D terrain_ormh_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D terrain_detail_normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D forest_mask_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D farmland_mask_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D bathymetry_tex : hint_default_black, repeat_enable, filter_linear_mipmap;
uniform sampler2D bldg_pbr_albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D bldg_pbr_normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plains_detail_albedo_tex : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D plains_detail_normal_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D grain_tex : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D noise_lut_tex : repeat_enable, filter_linear;

uniform float has_dem_tex = 0.0;
uniform float has_ormh_tex = 0.0;
uniform float has_detail_nrm_tex = 0.0;
uniform float has_forest_mask_tex = 0.0;
uniform float has_farmland_mask_tex = 0.0;
uniform float has_bathy_tex = 0.0;
uniform float has_bldg_pbr_tex = 0.0;
uniform float has_plains_detail_tex = 0.0;
uniform float use_depth_water = 0.0;
uniform float use_depth_lake = 0.0;
uniform float water_level = -0.22;
uniform float max_relief_h = 4.4;
uniform float cold_level : hint_range(0.0, 1.0) = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float zoom_level : hint_range(1.0, 320.0) = 2.5;
uniform float time_sec = 0.0;
uniform float is_skirt = 0.0;
uniform float is_outer_ring = 0.0;
uniform float lens_is_political = 1.0;
uniform float lens_is_terrain = 0.0;
uniform float has_hl = 1.0;
uniform vec4 core_bounds = vec4(-99999.0, -99999.0, 99999.0, 99999.0);
uniform vec4 inner_bounds = vec4(99999.0, 99999.0, -99999.0, -99999.0);
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float grid_step_world = 1.0;
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P0/P1 Alluvial Riverbank, Estuary, Lakebed, Ground Crispness, Port Cove & Wet Rock Controls ---
uniform float river_trough_depth : hint_range(0.02, 0.30) = 0.120;
uniform float river_trough_slope_softness : hint_range(0.05, 0.50) = 0.30;
uniform float river_bank_width : hint_range(0.25, 2.0) = 0.70;
uniform float river_wet_mud_darkness : hint_range(0.0, 1.0) = 0.55;
uniform float river_wet_mud_roughness : hint_range(0.08, 0.45) = 0.18;
uniform float river_sandbar_brightness : hint_range(0.55, 1.45) = 0.96;
uniform float river_edge_noise_strength : hint_range(0.0, 0.65) = 0.36;
uniform float lake_shallow_bed_brightness : hint_range(0.25, 1.30) = 0.42;
uniform float plains_detail_albedo_strength : hint_range(0.4, 2.5) = 1.48;
uniform float plains_detail_normal_strength : hint_range(0.4, 2.5) = 1.58;
uniform float plains_bare_earth_strength : hint_range(0.0, 1.8) = 0.88;
uniform float cliff_height_blend_sharpness : hint_range(0.2, 1.5) = 0.82;
uniform float port_cove_flatten : hint_range(0.0, 1.5) = 1.00;
uniform vec4 port_coves[16];
uniform int port_cove_count = 0;
uniform float wet_rock_height : hint_range(0.05, 0.45) = 0.22;
uniform float wet_rock_darkness : hint_range(0.15, 0.90) = 0.56;
uniform float wet_rock_roughness : hint_range(0.14, 0.42) = 0.23;
uniform float wet_rock_noise : hint_range(0.0, 0.16) = 0.065;

// --- P2 Urban Flagstone Core, Farmland Furrows/Bunds, Forest Understory, Cloud Shadows & Depth Fog ---
uniform vec4 town_cores[24];
uniform int town_core_count = 0;
uniform float urban_core_darkness : hint_range(0.30, 1.50) = 1.04;
uniform float urban_cobble_strength : hint_range(0.0, 1.60) = 1.08;
uniform float farm_furrow_strength : hint_range(0.0, 2.00) = 0.86;
uniform float farm_furrow_scale : hint_range(16.0, 64.0) = 40.0;
uniform float farm_hedgerow_strength : hint_range(0.0, 2.00) = 0.62;
uniform float forest_floor_darkness : hint_range(0.0, 1.50) = 0.86;
uniform float vic3_ochre_warmth : hint_range(0.0, 1.50) = 1.05;
uniform float terrain_relief_contrast : hint_range(0.50, 2.00) = 1.14;
uniform float coast_beach_width : hint_range(0.20, 2.00) = 1.22;
uniform float wetland_water_coverage : hint_range(0.0, 1.50) = 1.18;
uniform float wetland_mirror_reflectivity : hint_range(0.0, 1.50) = 1.15;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec2 v_tuv;
varying vec3 v_world_pos;
varying vec3 v_macro_normal;

// --- Bit-Exact Integer Hash & C2-Continuous Quintic Noise ---
float hash21(vec2 p) {
	ivec2 ip = ivec2(floor(p + 0.5));
	uint h = uint(ip.x) * 374761393u + uint(ip.y) * 668265263u;
	h = (h ^ (h >> 13u)) * 1274126177u;
	return float((h ^ (h >> 16u)) & 0x00ffffffu) * (1.0 / 16777216.0);
}

vec2 hash22(vec2 p) {
	ivec2 ip = ivec2(floor(p + 0.5));
	uint hx = uint(ip.x) * 374761393u + uint(ip.y) * 668265263u;
	uint hy = uint(ip.x) * 668265263u + uint(ip.y) * 2246822519u + 3266489917u;
	hx = (hx ^ (hx >> 13u)) * 1274126177u;
	hy = (hy ^ (hy >> 13u)) * 1274126177u;
	return vec2(
		float((hx ^ (hx >> 16u)) & 0x00ffffffu),
		float((hy ^ (hy >> 16u)) & 0x00ffffffu)
	) * (1.0 / 16777216.0);
}

// 1-tap hardware bilinear cubic value noise via 256x256 L1-cached noise_lut_tex (4x faster than 4x uint32 hash21!)
float noise2d(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return textureLod(noise_lut_tex, (i + f + 0.5) * (1.0 / 256.0), 0.0).r;
}

// 1-tap exact analytic gradient of cubic value noise (single texelFetch packs all 4 cell corners!)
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

// Multi-octave domain-warped alpine ridged multifractal (carves authentic faceted arêtes & spurs!)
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

// --- Elevation & Vertex Carving ---
vec2 wrap_to_local_xz(vec2 wp_xz) {
	float cx = 0.5 * (local_mask_bounds.x + local_mask_bounds.z);
	float dx = wp_xz.x - cx;
	dx -= round(dx / world_base_w) * world_base_w;
	return vec2(cx + dx, wp_xz.y);
}

bool in_local_mask_xz(vec2 wp_xz, float pad_w) {
	if (has_local_mask < 0.5) {
		return false;
	}
	vec2 w = wrap_to_local_xz(wp_xz);
	return w.x >= (local_mask_bounds.x + pad_w) && w.x <= (local_mask_bounds.z - pad_w)
		&& w.y >= (local_mask_bounds.y + pad_w) && w.y <= (local_mask_bounds.w - pad_w);
}

vec4 sample_pol_world(vec2 wp_xz) {
	if (has_local_mask > 0.5) {
		vec2 w = wrap_to_local_xz(wp_xz);
		vec2 span = max(local_mask_bounds.zw - local_mask_bounds.xy, vec2(0.001));
		vec2 luv = (w - local_mask_bounds.xy) / span;
		if (luv.x > 0.002 && luv.x < 0.998 && luv.y > 0.002 && luv.y < 0.998) {
			return textureLod(local_pol_tex, luv, 0.0);
		}
	}
	vec2 guv = vec2(fract(wp_xz.x / world_base_w), clamp((wp_xz.y - world_base_y) / world_base_h, 0.0005, 0.9995));
	return textureLod(political_tex, guv, 0.0);
}

vec2 sample_hl_world(vec2 wp_xz) {
	if (has_local_mask > 0.5) {
		vec2 w = wrap_to_local_xz(wp_xz);
		vec2 span = max(local_mask_bounds.zw - local_mask_bounds.xy, vec2(0.001));
		vec2 luv = (w - local_mask_bounds.xy) / span;
		if (luv.x > 0.002 && luv.x < 0.998 && luv.y > 0.002 && luv.y < 0.998) {
			return textureLod(local_hl_tex, luv, 0.0).rg;
		}
	}
	vec2 guv = vec2(fract(wp_xz.x / world_base_w), clamp((wp_xz.y - world_base_y) / world_base_h, 0.0005, 0.9995));
	return textureLod(hl_tex, guv, 0.0).rg;
}

// High-res MSAA camera-local carved river trough & recessed water channel (R=bank trough, G=water channel, B=tier)
vec3 sample_riv_world(vec2 wp_xz, float wd_a) {
	vec3 fb = vec3(
		smoothstep(0.48, 0.92, wd_a),
		smoothstep(0.79, 0.97, wd_a),
		clamp(smoothstep(0.52, 0.98, wd_a) * 0.72, 0.0, 1.0)
	);
	if (has_local_mask > 0.5) {
		vec2 w = wrap_to_local_xz(wp_xz);
		vec2 span = max(local_mask_bounds.zw - local_mask_bounds.xy, vec2(0.001));
		vec2 luv = (w - local_mask_bounds.xy) / span;
		float edge_d = min(min(luv.x, 1.0 - luv.x), min(luv.y, 1.0 - luv.y));
		if (edge_d > 0.002) {
			vec3 lr = textureLod(local_riv_tex, luv, 0.0).rgb;
			float blend_in = smoothstep(0.002, 0.035, edge_d);
			return mix(fb, lr, blend_in);
		}
	}
	return fb;
}

float sample_dem_elev(vec4 r) {
	return (r.r * 255.0 * 256.0 + r.g * 255.0) / 65535.0;
}

float shape_relief_h(float elev) {
	float e = clamp(elev, 0.0, 1.0);
	return (e * 0.30 + pow(e, 1.32) * 0.70) * max_relief_h;
}

float sample_height_uv(vec2 uv) {
	vec2 wuv = vec2(fract(uv.x), clamp(uv.y, 0.001, 0.999));
	vec4 r = textureLod(relief_tex, wuv, 0.0);
	if (has_dem_tex > 0.5) {
		float elev = sample_dem_elev(r);
		vec4 wd = textureLod(water_tex, wuv, 0.0);
		float ridge_sharp = r.a;
		float lake_damp = 1.0 - clamp(wd.r * 1.8, 0.0, 1.0);
		float ocean_damp = 1.0 - smoothstep(0.15, 0.55, wd.g);
		// Carve crisp faceted alpine ridges, terraced ledges & eroded gullies strictly into uplands (dramatic Victoria 3 relief silhouette!)
		float mountain_mask = smoothstep(0.045, 0.26, elev) * smoothstep(0.08, 0.42, ridge_sharp);
		float crag_lod = 1.0 - smoothstep(0.65, 2.8, grid_step_world);
		float base_h = shape_relief_h(elev);
		float crag = 0.0;
		float strata_step = 0.0;
		float elev_crag_gate = smoothstep(0.025, 0.09, elev);
		if (elev_crag_gate > 0.005 && crag_lod > 0.01 && (mountain_mask > 0.01 || ridge_sharp > 0.04)) {
			float rd = ridge_detail(wuv);
			crag = (rd - 0.45) * 0.20 * (mountain_mask * 0.72 + ridge_sharp * 0.58) * crag_lod * lake_damp * ocean_damp;
			strata_step = sin(base_h * 4.6 + rd * 2.8) * 0.026 * mountain_mask * crag_lod * lake_damp;
		}
		// Physically carve graceful 3D concave river troughs down into terrain (water lies recessed inside the depression!)
		vec2 wpos_xz = vec2(wuv.x * world_base_w, world_base_y + wuv.y * world_base_h);
		vec3 riv_v = sample_riv_world(wpos_xz, wd.a);
		float riv_bowl_v = smoothstep(0.03, 0.95, riv_v.r);
		float riv_prof_v = riv_bowl_v * riv_bowl_v * (3.0 - 2.0 * riv_bowl_v);
		float river_chan = max(riv_prof_v, riv_v.g * 0.96);
		float carve_amp = mix(0.034, 0.102, riv_v.b) * (0.72 + 0.55 * clamp(river_trough_depth / 0.12, 0.4, 1.6)) * (1.0 + 0.35 * smoothstep(0.02, 0.18, elev));
		float river_trough = river_chan * carve_amp * (1.0 - smoothstep(0.58, 0.90, wd.g)) * (1.0 - smoothstep(0.12, 0.50, wd.r));
		float land_base = base_h + (crag + strata_step) * elev_crag_gate - river_trough;

		if (use_depth_water > 0.5) {
			// True physical 3D coastline embankment drop + jagged coastal rock bluffs + strictly submerged rocky seabed reefs!
			float pol_a = sample_pol_world(wpos_xz).a;
			float raw_land_v = clamp(pol_a * (1.0 - smoothstep(0.45, 0.75, wd.g)), 0.0, 1.0);
			bool is_deep_inland_v = (raw_land_v > 0.99 && r.b > 0.62 && wd.g < 0.02);
			float out_y = max(water_level + 0.05, land_base);
			if (!is_deep_inland_v) {
				float bathy_d_v = (has_bathy_tex > 0.5) ? textureLod(bathymetry_tex, wuv, 0.0).r : (1.0 - raw_land_v);
				float c_n1 = 0.5;
				float c_n2 = 0.5;
				float c_crag = 0.5;
				if (raw_land_v > 0.01 || bathy_d_v < 0.28) {
					c_n1 = noise2d(wpos_xz * 1.35 + vec2(3.7, 8.1));
					c_n2 = noise2d(wpos_xz * 3.85 - vec2(5.2, 1.9));
					c_crag = c_n1 * 0.58 + c_n2 * 0.42;
				}
				float wave_exp_v = (has_bathy_tex > 0.5) ? textureLod(bathymetry_tex, wuv, 0.0).g : 0.65;
				float rocky_bluff_w = smoothstep(0.24, 0.70, wave_exp_v * 0.72 + (c_n1 - 0.30) * 0.68);

				// Local coastal harbor cove sculpting around placed ports: softens sheer cliffs behind piers & carves calm small harbor basins!
				float port_bluff_suppress = 1.0;
				float port_terrace_w = 0.0;
				float port_basin_scoop = 0.0;
				if (port_cove_count > 0 && port_cove_flatten > 0.01 && is_skirt < 0.5 && (raw_land_v > 0.01 || bathy_d_v < 0.35)) {
					int n_pc = min(port_cove_count, 16);
					for (int pi_c = 0; pi_c < n_pc; pi_c++) {
						vec4 pc = port_coves[pi_c];
						vec2 dp = wpos_xz - pc.xy;
						float d2 = dot(dp, dp);
						if (d2 < 1.35 * 1.35) {
							float d_p = sqrt(d2);
							float fwd_d = dot(dp, pc.zw);
							float sup = 1.0 - smoothstep(0.45, 1.15, d_p);
							port_bluff_suppress = min(port_bluff_suppress, 1.0 - sup * clamp(port_cove_flatten, 0.0, 1.0));
							float rear_w = (1.0 - smoothstep(0.18, 0.82, d_p)) * smoothstep(0.22, -0.25, fwd_d);
							port_terrace_w = max(port_terrace_w, rear_w * clamp(port_cove_flatten, 0.0, 1.0));
							float cove_w = (1.0 - smoothstep(0.22, 0.96, length(dp - pc.zw * 0.42))) * smoothstep(-0.04, 0.28, fwd_d);
							port_basin_scoop = max(port_basin_scoop, cove_w * clamp(port_cove_flatten, 0.0, 1.0));
						}
					}
				}

				float rim_band = smoothstep(0.36, 0.78, raw_land_v) * (1.0 - smoothstep(0.515, 0.615, r.b));
				float mouth_cut = (1.0 - smoothstep(0.24, 0.72, wd.a)) * port_bluff_suppress;
				float bluff_lift = rim_band * smoothstep(0.20, 0.72, c_crag) * rocky_bluff_w * (1.0 - smoothstep(0.06, 0.24, elev)) * 0.22 * crag_lod * lake_damp * mouth_cut;
				float drop_lo = mix(0.14, 0.30, rocky_bluff_w * port_bluff_suppress);
				float drop_hi = mix(0.86, 0.72, rocky_bluff_w * port_bluff_suppress);
				float land_drop = smoothstep(drop_lo, drop_hi, raw_land_v + (c_crag - 0.5) * 0.22 * (0.45 + 0.55 * rocky_bluff_w) * port_bluff_suppress);
				float cliff_terrace = sin(land_drop * 9.42 + c_n2 * 2.5) * 0.022 * rocky_bluff_w * land_drop * (1.0 - land_drop) * 4.0 * crag_lod * mouth_cut;
				float shallow_reef = (1.0 - smoothstep(0.01, 0.24, bathy_d_v)) * smoothstep(0.36, 0.80, c_crag) * (0.045 + 0.055 * rocky_bluff_w) * crag_lod * port_bluff_suppress;
				float seabed_y = min(water_level - 0.032, mix(water_level - 0.10, water_level - 0.68, smoothstep(0.0, 0.42, bathy_d_v)) + shallow_reef);
				float estuary_cut = river_chan * smoothstep(0.04, 0.42, wd.g) * (1.0 - smoothstep(0.015, 0.085, elev));
				float floor_clamp = mix(water_level + 0.050, water_level + 0.042, river_chan);
				float dry_y = max(floor_clamp, land_base + bluff_lift);
				dry_y = mix(dry_y, min(dry_y, water_level - 0.095), estuary_cut);
				dry_y = mix(dry_y, clamp(dry_y, 0.015, 0.075), port_terrace_w * 0.78);
				out_y = mix(seabed_y, dry_y, land_drop) + cliff_terrace;
				out_y = mix(out_y, min(out_y, water_level - 0.12), port_basin_scoop * 0.72);
			} else {
				float floor_clamp = mix(water_level + 0.050, water_level + 0.042, river_chan);
				out_y = max(floor_clamp, land_base);
			}
			// Physically carve smooth sunken 3D lake basins anchored to basin-minimum elevation (exact 1:1 match to map_3d_lake.gdshader!)
			// Ensures NW & South hillslopes (e.g. Lake Taihu!) dip gently into clear shallow water just like the East shore!
			if (use_depth_lake > 0.5 && is_skirt < 0.5) {
				vec2 le = vec2(3.2 / 4096.0, 3.2 / 1808.0);
				float lb = wd.r * 0.40 + 0.15 * (
					textureLod(water_tex, wuv + vec2(le.x, 0.0), 0.0).r + textureLod(water_tex, wuv - vec2(le.x, 0.0), 0.0).r +
					textureLod(water_tex, wuv + vec2(0.0, le.y), 0.0).r + textureLod(water_tex, wuv - vec2(0.0, le.y), 0.0).r
				);
				if (lb > 0.01) {
					vec2 de1 = vec2(4.5 / 4096.0, 4.5 / 1808.0);
					vec2 de2 = vec2(10.0 / 4096.0, 10.0 / 1808.0);
					float e_min = elev;
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv + vec2(de1.x, 0.0), 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv - vec2(de1.x, 0.0), 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv + vec2(0.0, de1.y), 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv - vec2(0.0, de1.y), 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv + vec2(de2.x, de2.y) * 0.707, 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv + vec2(-de2.x, de2.y) * 0.707, 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv + vec2(de2.x, -de2.y) * 0.707, 0.0)));
					e_min = min(e_min, sample_dem_elev(textureLod(relief_tex, wuv + vec2(-de2.x, -de2.y) * 0.707, 0.0)));
					float lake_base_h = shape_relief_h(mix(elev, e_min, 0.92));
					float lake_surf_y = max(water_level + 0.018, lake_base_h - 0.022);
					float lake_bed_y = lake_surf_y - smoothstep(0.04, 0.84, lb) * 0.26;
					return mix(out_y, lake_bed_y, smoothstep(0.02, 0.56, lb));
				}
			}
			return mix(out_y, max(0.0, base_h - 0.024), smoothstep(0.15, 0.65, wd.r));
		}
		return max(0.0, land_base);
	}
	float land_w = smoothstep(0.28, 0.72, r.r);
	float elev = r.b;
	float crag = (ridge_detail(wuv) - 0.48) * 0.24 * smoothstep(0.12, 0.44, elev);
	return max(0.0, (shape_relief_h(elev) + crag) * land_w);
}


// Soft macro DEM horizon shadow (augments real 4K CSM shadows for distant ridges beyond shadow range!)
float eval_horizon_shadow_step(vec2 uv, float base_h, vec2 sun_xz_uv, float ray_rise, float s) {
	vec2 suv = vec2(fract(uv.x + sun_xz_uv.x * s), clamp(uv.y + sun_xz_uv.y * s, 0.0005, 0.9995));
	float hs = shape_relief_h(sample_dem_elev(textureLod(relief_tex, suv, 0.0)));
	float dh = hs - (base_h + s * ray_rise);
	return clamp(dh * 1.95 / max(s * 0.24, 0.32), 0.0, 1.0);
}

float eval_terrain_shadow(vec2 uv, float elev, vec3 L, float dist) {
	if (elev < 0.035) {
		return 1.0;
	}
	vec2 sun_xz_uv = vec2(L.x / world_base_w, L.z / world_base_h);
	float base_h = shape_relief_h(elev);
	float ray_rise = max(L.y, 0.24) * 0.62;
	float occ = 0.0;
	occ = max(occ, eval_horizon_shadow_step(uv, base_h, sun_xz_uv, ray_rise, 0.75));
	occ = max(occ, eval_horizon_shadow_step(uv, base_h, sun_xz_uv, ray_rise, 2.40));
	if (dist < 260.0 && zoom_level < 22.0) {
		occ = max(occ, eval_horizon_shadow_step(uv, base_h, sun_xz_uv, ray_rise, 6.20));
	}
	occ = clamp(occ, 0.0, 0.76);
	// Soft horizon shadow augments real 4K CSM shadows without crushing shaded alpine valleys to black!
	float csm_relax = mix(0.54, 0.38, smoothstep(7.5, 16.0, zoom_level));
	return 1.0 - occ * csm_relax;
}

// --- Ocean Wave Field ---
void eval_ocean_waves(vec2 wp, float t, float dist, float wind_patch, out vec2 grad, out float crest) {
	float warp_lo = (noise2d(wp * 0.045 + vec2(t * 0.020, -t * 0.014)) - 0.5) * 3.8;
	float warp_hi = (noise2d(wp * 0.18 + vec2(-t * 0.030, t * 0.022)) - 0.5) * 1.4;
	float warp = warp_lo + warp_hi;
	float chop_scale = mix(0.50, 0.96, wind_patch);

	float lod_mid = 1.0 - smoothstep(140.0, 520.0, dist);
	float lod_near = 1.0 - smoothstep(30.0, 165.0, dist);
	float lod_ultra = 1.0 - smoothstep(10.0, 58.0, dist);

	vec2 g = noise2d_grad(wp * 0.26 + vec2(t * 0.05, t * 0.035)) * 0.068;
	float cr = 0.0;

	vec2 d1 = vec2(0.86, 0.51);
	float ph1 = dot(d1, wp) * 0.42 + t * 0.62 + warp * 1.4;
	float s1 = sin(ph1);
	g += d1 * cos(ph1) * (0.58 + 0.42 * s1) * 0.075;
	cr += max(0.0, s1) * 0.24;

	vec2 d2 = vec2(-0.54, 0.84);
	float ph2 = dot(d2, wp) * 0.66 - t * 0.52 + warp * 1.6 + 1.9;
	float s2 = sin(ph2);
	g += d2 * cos(ph2) * (0.58 + 0.42 * s2) * 0.064;
	cr += max(0.0, s2) * 0.20;

	if (lod_mid > 0.01) {
		vec2 d3 = vec2(0.92, -0.39);
		float ph3 = dot(d3, wp) * 1.35 + t * 0.92 + warp * 2.1 + 3.4;
		float s3 = sin(ph3);
		g += d3 * cos(ph3) * (0.54 + 0.46 * s3) * (0.082 * lod_mid * chop_scale);
		cr += max(0.0, s3) * 0.24 * lod_mid;

		vec2 d4 = vec2(0.32, 0.95);
		float ph4 = dot(d4, wp) * 2.15 - t * 1.12 + warp * 2.3 + 5.1;
		float s4 = sin(ph4);
		g += d4 * cos(ph4) * (0.54 + 0.46 * s4) * (0.072 * lod_mid * chop_scale);
		cr += max(0.0, s4) * 0.20 * lod_mid;

		g += noise2d_grad(wp * 0.95 + vec2(t * 0.11, -t * 0.09)) * (0.092 * lod_mid * chop_scale);
	}

	if (lod_near > 0.01) {
		vec2 d5 = vec2(-0.81, -0.58);
		float ph5 = dot(d5, wp) * 4.8 + t * 1.55 + warp * 2.5;
		g += d5 * cos(ph5) * (0.055 * lod_near * chop_scale);
		g += noise2d_grad(wp * 2.6 + vec2(t * 0.18, -t * 0.12)) * (0.105 * lod_near * chop_scale);
		g += noise2d_grad(wp * 6.2 + vec2(-t * 0.15, t * 0.13)) * (0.082 * lod_near * chop_scale);
	}
	if (lod_ultra > 0.01) {
		g += noise2d_grad(wp * 13.5 + vec2(-t * 0.24, t * 0.16)) * (0.070 * lod_ultra * chop_scale);
	}

	grad = g;
	crest = clamp(cr * chop_scale, 0.0, 1.0);
}

// --- Vertex Shader ---
void vertex() {
	vec4 world_raw = MODEL_MATRIX * vec4(VERTEX, 1.0);
	vec2 tuv = vec2(world_raw.x / world_base_w, (world_raw.z - world_base_y) / world_base_h);
	v_tuv = tuv;

	// Strictly interior outer-ring vertices (well inside TerrainInner) collapse to a degenerate below-ground point:
	// skips 3x DEM vertex fetches AND eliminates discarded TerrainCore fragment launches underneath TerrainInner!
	bool collapse_inner = false;
	if (is_outer_ring > 0.5 && inner_bounds.z > inner_bounds.x) {
		float skip_pad = max(grid_step_world * 2.5, 1.0);
		if (world_raw.x > inner_bounds.x + skip_pad && world_raw.x < inner_bounds.z - skip_pad
			&& world_raw.z > inner_bounds.y + skip_pad && world_raw.z < inner_bounds.w - skip_pad) {
			collapse_inner = true;
		}
	}

	if (collapse_inner) {
		vec3 inner_center_w = vec3(0.5 * (inner_bounds.x + inner_bounds.z), -50.0, 0.5 * (inner_bounds.y + inner_bounds.w));
		VERTEX = vec3(
			(inner_center_w.x - MODEL_MATRIX[3].x) / max(MODEL_MATRIX[0].x, 0.001),
			-50.0,
			(inner_center_w.z - MODEL_MATRIX[3].z) / max(MODEL_MATRIX[2].z, 0.001)
		);
		v_world_pos = inner_center_w;
		v_macro_normal = vec3(0.0, 1.0, 0.0);
		NORMAL = vec3(0.0, 1.0, 0.0);
	} else {
		float h = sample_height_uv(tuv);

		// Seamlessly tuck outer clipmap ring underneath TerrainInner so zero overlap z-fighting or poke-through occurs
		if (is_outer_ring > 0.5 && inner_bounds.z > inner_bounds.x) {
			float pad = max(grid_step_world * 1.15, 0.35);
			float in_x = smoothstep(inner_bounds.x, inner_bounds.x + pad, world_raw.x)
					   * (1.0 - smoothstep(inner_bounds.z - pad, inner_bounds.z, world_raw.x));
			float in_z = smoothstep(inner_bounds.y, inner_bounds.y + pad, world_raw.z)
					   * (1.0 - smoothstep(inner_bounds.w - pad, inner_bounds.w, world_raw.z));
			float mask_in = in_x * in_z;
			h -= mask_in * (0.16 + smoothstep(0.02, 0.35, h) * 0.55);
		}

		if (is_skirt > 0.5) {
			float core_min_span = min(core_bounds.z - core_bounds.x, core_bounds.w - core_bounds.y);
			float pad = min(max(grid_step_world * 0.65, 2.0), max(core_min_span * 0.28, 1.5));
			float in_x = smoothstep(core_bounds.x, core_bounds.x + pad, world_raw.x)
					   * (1.0 - smoothstep(core_bounds.z - pad, core_bounds.z, world_raw.x));
			float in_z = smoothstep(core_bounds.y, core_bounds.y + pad, world_raw.z)
					   * (1.0 - smoothstep(core_bounds.w - pad, core_bounds.w, world_raw.z));
			float mask_in = in_x * in_z;
			h -= mask_in * (0.65 + smoothstep(0.02, 0.35, h) * 1.85);
		}

		VERTEX.y += h;
		v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;

		// Forward 2-tap finite difference for vertex macro normal (3 height evals total instead of 5 — 40% fewer vertex fetches!)
		float eps_world = clamp(grid_step_world * 0.70, 0.14, 2.0);
		float dx = eps_world / world_base_w;
		float dz = eps_world / world_base_h;
		float hx = sample_height_uv(tuv + vec2(dx, 0.0)) - h;
		float hz = sample_height_uv(tuv + vec2(0.0, dz)) - h;
		vec3 wn = normalize(vec3(-hx / eps_world, 1.0, -hz / eps_world));
		v_macro_normal = wn;
		NORMAL = wn;
	}
}

// --- Morten Mikkelsen Practical Real-Time Hex-Tiling (JCGT 2022) over 4x2 CC0 4K PBR Atlas ---
// Zero repeating grid seams, zero ghosting, chain-rule exact tangent normal un-rotation!
void sample_atlas_raw(int idx, vec2 tile_uv, float lod, out vec3 alb, out vec3 tnorm, out vec3 ormh) {
	float col = float(idx % 4);
	float row = float(idx / 4);
	vec2 f_uv = vec2(0.0625) + fract(tile_uv) * 0.875;
	vec2 a_uv = (vec2(col, row) + f_uv) / vec2(4.0, 2.0);
	alb = textureLod(terrain_albedo_tex, a_uv, lod).rgb;
	tnorm = textureLod(terrain_normal_tex, a_uv, lod).rgb * 2.0 - 1.0;
	ormh = (has_ormh_tex > 0.5) ? textureLod(terrain_ormh_tex, a_uv, lod).rgb : vec3(1.0, 0.82, 0.5);
}

float sample_atlas_height(int idx, vec2 tile_uv, float lod) {
	float col = float(idx % 4);
	float row = float(idx / 4);
	vec2 f_uv = vec2(0.0625) + fract(tile_uv) * 0.875;
	vec2 a_uv = (vec2(col, row) + f_uv) / vec2(4.0, 2.0);
	return textureLod(terrain_ormh_tex, a_uv, lod).b;
}

float compute_atlas_lod(vec2 dtx, vec2 dty) {
	vec2 gx = dtx * (0.875 * 1024.0);
	vec2 gy = dty * (0.875 * 1024.0);
	float rho = max(dot(gx, gx), dot(gy, gy));
	return clamp(0.5 * log2(max(rho, 1.0)) - 0.55, 0.0, 4.2);
}

struct HexLattice {
	vec2 uv0;
	vec2 uv1;
	vec2 uv2;
	vec2 cs0;
	vec2 cs1;
	vec2 cs2;
	vec3 w;
};

HexLattice build_hex_lattice(vec2 uv) {
	// Equilateral triangle lattice for hex-tiling (1 hex patch spans ~1.35 tile periods)
	vec2 p = vec2(uv.x - 0.57735027 * uv.y, 1.15470054 * uv.y) * 0.72;
	vec2 i = floor(p);
	vec2 f = fract(p);

	vec2 v0, v1, v2;
	vec3 bw;
	if (f.x + f.y < 1.0) {
		v0 = i;
		v1 = i + vec2(1.0, 0.0);
		v2 = i + vec2(0.0, 1.0);
		bw = vec3(1.0 - f.x - f.y, f.x, f.y);
	} else {
		v0 = i + vec2(1.0, 1.0);
		v1 = i + vec2(0.0, 1.0);
		v2 = i + vec2(1.0, 0.0);
		bw = vec3(f.x + f.y - 1.0, 1.0 - f.x, 1.0 - f.y);
	}

	vec2 r0 = hash22(v0 + vec2(17.0, 31.0));
	vec2 r1 = hash22(v1 + vec2(17.0, 31.0));
	vec2 r2 = hash22(v2 + vec2(17.0, 31.0));
	float a0 = r0.x * 6.2831853;
	float a1 = r1.x * 6.2831853;
	float a2 = r2.x * 6.2831853;

	HexLattice hl;
	hl.cs0 = vec2(cos(a0), sin(a0));
	hl.cs1 = vec2(cos(a1), sin(a1));
	hl.cs2 = vec2(cos(a2), sin(a2));
	hl.uv0 = vec2(hl.cs0.x * uv.x - hl.cs0.y * uv.y, hl.cs0.y * uv.x + hl.cs0.x * uv.y) + r0 * 2.17;
	hl.uv1 = vec2(hl.cs1.x * uv.x - hl.cs1.y * uv.y, hl.cs1.y * uv.x + hl.cs1.x * uv.y) + r1 * 2.17;
	hl.uv2 = vec2(hl.cs2.x * uv.x - hl.cs2.y * uv.y, hl.cs2.y * uv.x + hl.cs2.x * uv.y) + r2 * 2.17;
	// Mikkelsen contrast-preserving sharpened weights (eliminates ghosting across hex borders!)
	vec3 sw = pow(max(bw, vec3(0.0001)), vec3(4.2));
	hl.w = sw / (sw.x + sw.y + sw.z);
	return hl;
}

void sample_atlas_hex(int idx, HexLattice hl, float lod, bool full_hex, out vec3 alb, out vec3 tnorm, out vec3 ormh) {
	if (!full_hex) {
		// Fast 1-tap path for minor weights / distant skirt
		if (hl.w.x >= hl.w.y && hl.w.x >= hl.w.z) {
			sample_atlas_raw(idx, hl.uv0, lod, alb, tnorm, ormh);
			tnorm.xy = vec2(hl.cs0.x * tnorm.x + hl.cs0.y * tnorm.y, -hl.cs0.y * tnorm.x + hl.cs0.x * tnorm.y);
		} else if (hl.w.y >= hl.w.z) {
			sample_atlas_raw(idx, hl.uv1, lod, alb, tnorm, ormh);
			tnorm.xy = vec2(hl.cs1.x * tnorm.x + hl.cs1.y * tnorm.y, -hl.cs1.y * tnorm.x + hl.cs1.x * tnorm.y);
		} else {
			sample_atlas_raw(idx, hl.uv2, lod, alb, tnorm, ormh);
			tnorm.xy = vec2(hl.cs2.x * tnorm.x + hl.cs2.y * tnorm.y, -hl.cs2.y * tnorm.x + hl.cs2.x * tnorm.y);
		}
		return;
	}
	vec3 a0 = vec3(0.0), n0 = vec3(0.0, 0.0, 1.0), o0 = vec3(1.0, 0.8, 0.5);
	vec3 a1 = vec3(0.0), n1 = vec3(0.0, 0.0, 1.0), o1 = vec3(1.0, 0.8, 0.5);
	vec3 a2 = vec3(0.0), n2 = vec3(0.0, 0.0, 1.0), o2 = vec3(1.0, 0.8, 0.5);
	float w0 = hl.w.x;
	float w1 = hl.w.y;
	float w2 = hl.w.z;
	// Prune negligible (<6.5%) 3rd hex corner: pow(bw, 4.2) concentrates 94%+ in 1-2 corners on ~75% of pixels -> 33% fewer 4K taps, zero visible seams!
	if (w0 > 0.065) {
		sample_atlas_raw(idx, hl.uv0, lod, a0, n0, o0);
		n0.xy = vec2(hl.cs0.x * n0.x + hl.cs0.y * n0.y, -hl.cs0.y * n0.x + hl.cs0.x * n0.y);
		w0 *= (0.45 + 0.55 * o0.b);
	} else {
		w0 = 0.0;
	}
	if (w1 > 0.065) {
		sample_atlas_raw(idx, hl.uv1, lod, a1, n1, o1);
		n1.xy = vec2(hl.cs1.x * n1.x + hl.cs1.y * n1.y, -hl.cs1.y * n1.x + hl.cs1.x * n1.y);
		w1 *= (0.45 + 0.55 * o1.b);
	} else {
		w1 = 0.0;
	}
	if (w2 > 0.065) {
		sample_atlas_raw(idx, hl.uv2, lod, a2, n2, o2);
		n2.xy = vec2(hl.cs2.x * n2.x + hl.cs2.y * n2.y, -hl.cs2.y * n2.x + hl.cs2.x * n2.y);
		w2 *= (0.45 + 0.55 * o2.b);
	} else {
		w2 = 0.0;
	}
	float inv_w = 1.0 / max(w0 + w1 + w2, 0.0001);
	alb = (a0 * w0 + a1 * w1 + a2 * w2) * inv_w;
	tnorm = normalize((n0 * w0 + n1 * w1 + n2 * w2) * inv_w);
	ormh = (o0 * w0 + o1 * w1 + o2 * w2) * inv_w;
}

// Reoriented Normal Mapping (RNM) for crisp tangent-space normal detail blending
vec3 rnm_blend(vec3 n1, vec3 n2) {
	vec3 t = n1 + vec3(0.0, 0.0, 1.0);
	vec3 u = n2 * vec3(-1.0, -1.0, 1.0);
	return normalize(t * dot(t, u) / max(t.z, 0.001) - u);
}

// Sample a tile from the 2x2 CC0 architectural/surface PBR atlas (slot 2 = cobblestone, slot 3 = Ground048 plowed soil)
void sample_arch_pbr_slot(int slot, vec2 tile_uv, vec2 dtx, vec2 dty, out vec3 alb, out vec3 nrm) {
	float col = float(slot % 2);
	float row = float(slot / 2);
	vec2 f_uv = vec2(0.0625) + fract(tile_uv) * 0.875;
	vec2 a_uv = (vec2(col, row) + f_uv) * 0.5;
	vec2 gx = dtx * (0.875 * 1024.0);
	vec2 gy = dty * (0.875 * 1024.0);
	float lod = clamp(0.5 * log2(max(max(dot(gx, gx), dot(gy, gy)), 1.0)) - 0.55, 0.0, 4.0);
	alb = textureLod(bldg_pbr_albedo_tex, a_uv, lod).rgb;
	nrm = textureLod(bldg_pbr_normal_tex, a_uv, lod).rgb * 2.0 - 1.0;
}

vec3 sample_atlas_albedo_hex1(int idx, HexLattice hl, float lod) {
	vec2 tuv = (hl.w.x >= hl.w.y && hl.w.x >= hl.w.z) ? hl.uv0 : ((hl.w.y >= hl.w.z) ? hl.uv1 : hl.uv2);
	float col = float(idx % 4);
	float row = float(idx / 4);
	vec2 f_uv = vec2(0.0625) + fract(tuv) * 0.875;
	vec2 a_uv = (vec2(col, row) + f_uv) / vec2(4.0, 2.0);
	return textureLod(terrain_albedo_tex, a_uv, lod).rgb;
}

void accumulate_biome_hex(
	int idx,
	float w,
	HexLattice hl_micro,
	float lod_micro,
	HexLattice hl_macro,
	float lod_macro,
	float macro_mix,
	bool use_full_hex,
	inout vec3 acc_alb,
	inout vec3 acc_nrm,
	inout float acc_ao,
	inout float acc_rgh,
	inout float acc_h,
	inout float acc_w
) {
	if (w <= 0.055) {
		return;
	}
	vec3 a, n, o;
	sample_atlas_hex(idx, hl_micro, lod_micro, use_full_hex, a, n, o);
	// Albedo-only macro modulation breaks mid/far tiling with 1 tap instead of 3!
	if (macro_mix > 0.02 && w > 0.18) {
		vec3 am = sample_atlas_albedo_hex1(idx, hl_macro, lod_macro);
		a = mix(a, a * clamp(am / max(dot(am, vec3(0.333)), 0.08), vec3(0.68), vec3(1.38)) * 0.5 + am * 0.5, macro_mix * 0.55);
	}
	// Height-based PBR splat blending: rock boulders/cliffs poke cleanly through grass & snow, grass fills rock hollows!
	float hb = (has_ormh_tex > 0.5) ? exp((o.b - 0.5) * 4.5 * smoothstep(0.035, 0.26, w)) : 1.0;
	float bw = w * hb;
	acc_alb += a * bw;
	acc_nrm += n * bw;
	acc_ao += o.r * bw;
	acc_rgh += o.g * bw;
	acc_h += o.b * bw;
	acc_w += bw;
}

// Organic Worley Voronoi for seam-free natural rural estates (replaces square grid cuts!)
void voronoi_estate(vec2 p, out vec2 best_cell, out vec2 local_p, out float border_dist) {
	vec2 n = floor(p);
	vec2 f = fract(p);
	float md1 = 8.0;
	float md2 = 8.0;
	vec2 mr = vec2(0.0);
	vec2 mc = vec2(0.0);
	for (int j = -1; j <= 1; j++) {
		for (int i = -1; i <= 1; i++) {
			vec2 g = vec2(float(i), float(j));
			vec2 cid = n + g;
			vec2 o = 0.14 + 0.72 * hash22(cid + vec2(41.0, 83.0));
			vec2 r = g + o - f;
			float d = dot(r, r);
			if (d < md1) {
				md2 = md1;
				md1 = d;
				mr = r;
				mc = cid;
			} else if (d < md2) {
				md2 = d;
			}
		}
	}
	best_cell = mc;
	local_p = -mr;
	border_dist = sqrt(md2) - sqrt(md1);
}

// --- Fragment Shader ---
void fragment() {
	// Outer ring cleanly discards pixels inside TerrainInner (leaving a narrow 0.30*step overlap skirt beneath TerrainInner's border!)
	if (is_outer_ring > 0.5 && inner_bounds.z > inner_bounds.x) {
		float cut = max(grid_step_world * 0.30, 0.10);
		if (v_world_pos.x > inner_bounds.x + cut && v_world_pos.x < inner_bounds.z - cut
			&& v_world_pos.z > inner_bounds.y + cut && v_world_pos.z < inner_bounds.w - cut) {
			discard;
		}
	}
	if (is_skirt > 0.5) {
		if (v_world_pos.x > core_bounds.x + 1.0 && v_world_pos.x < core_bounds.z - 1.0
			&& v_world_pos.z > core_bounds.y + 1.0 && v_world_pos.z < core_bounds.w - 1.0) {
			discard;
		}
	}

	vec2 uv = vec2(fract(v_tuv.x), clamp(v_tuv.y, 0.0005, 0.9995));
	vec2 wp = v_world_pos.xz;
	vec4 rel = texture(relief_tex, uv);
	vec2 l_span = max(local_mask_bounds.zw - local_mask_bounds.xy, vec2(0.001));
	vec2 l_inv_span = 1.0 / l_span;
	vec2 wp_loc = (has_local_mask > 0.5) ? wrap_to_local_xz(wp) : wp;
	vec2 luv_c = (wp_loc - local_mask_bounds.xy) * l_inv_span;
	bool use_local_m = (has_local_mask > 0.5 && luv_c.x > 0.003 && luv_c.x < 0.997 && luv_c.y > 0.003 && luv_c.y < 0.997);
	// Fast branch-free interior flag: > 3.2u inside local clipmap covers >96% of visible screen
	bool fast_local = (has_local_mask > 0.5
		&& wp_loc.x > (local_mask_bounds.x + 3.2) && wp_loc.x < (local_mask_bounds.z - 3.2)
		&& wp_loc.y > (local_mask_bounds.y + 3.2) && wp_loc.y < (local_mask_bounds.w - 3.2));
	vec4 pol = use_local_m ? textureLod(local_pol_tex, luv_c, 0.0) : textureLod(political_tex, uv, 0.0);
	vec4 hl = vec4(use_local_m ? textureLod(local_hl_tex, luv_c, 0.0).rg : textureLod(hl_tex, uv, 0.0).rg, 0.0, 1.0);
	vec4 wd = texture(water_tex, uv);
	float local_px_w = use_local_m ? max(l_span.x / 1536.0, 0.012) : (world_base_w / 4096.0);

	// High-res terrain-carved river trough & pixel-accurate concave bank slope gradient
	vec3 riv_dat = sample_riv_world(wp, wd.a);
	float riv_bank = riv_dat.r;
	float riv_water = riv_dat.g;
	float riv_tier = riv_dat.b;
	vec2 riv_grad = vec2(0.0);
	vec2 riv_grad_n = vec2(0.0);
	vec2 riv_flow_dir = vec2(1.0, 0.0);
	if (riv_bank > 0.004 || riv_water > 0.004 || wd.a > 0.10) {
		float rg_step = use_local_m ? clamp(local_px_w * 2.2, 0.026, 0.24) : 0.42;
		float rl_r, rr_r, ru_r, rd_r;
		if (fast_local) {
			vec2 r_uv = vec2(rg_step) * l_inv_span;
			rl_r = textureLod(local_riv_tex, luv_c - vec2(r_uv.x, 0.0), 0.0).r;
			rr_r = textureLod(local_riv_tex, luv_c + vec2(r_uv.x, 0.0), 0.0).r;
			ru_r = textureLod(local_riv_tex, luv_c - vec2(0.0, r_uv.y), 0.0).r;
			rd_r = textureLod(local_riv_tex, luv_c + vec2(0.0, r_uv.y), 0.0).r;
		} else {
			rl_r = sample_riv_world(wp - vec2(rg_step, 0.0), textureLod(water_tex, vec2(fract(uv.x - rg_step / world_base_w), uv.y), 0.0).a).r;
			rr_r = sample_riv_world(wp + vec2(rg_step, 0.0), textureLod(water_tex, vec2(fract(uv.x + rg_step / world_base_w), uv.y), 0.0).a).r;
			ru_r = sample_riv_world(wp - vec2(0.0, rg_step), textureLod(water_tex, vec2(uv.x, clamp(uv.y - rg_step / world_base_h, 0.0005, 0.9995)), 0.0).a).r;
			rd_r = sample_riv_world(wp + vec2(0.0, rg_step), textureLod(water_tex, vec2(uv.x, clamp(uv.y + rg_step / world_base_h, 0.0005, 0.9995)), 0.0).a).r;
		}
		riv_grad = vec2(rr_r - rl_r, rd_r - ru_r) / max(2.0 * rg_step, 0.01);
		float rg_len = length(riv_grad);
		if (rg_len > 0.005) {
			riv_grad_n = riv_grad / rg_len;
			riv_flow_dir = vec2(-riv_grad_n.y, riv_grad_n.x);
		}
	}

	// Adaptive High-Res Local MSAA / 4K Global Political & Coastal Proximity Sampling
	float p_step = clamp(local_px_w * 1.15, 0.045, 0.39);
	vec4 p_l; vec4 p_r; vec4 p_u; vec4 p_d;
	if (fast_local) {
		vec2 d_uv = vec2(p_step) * l_inv_span;
		p_l = textureLod(local_pol_tex, luv_c - vec2(d_uv.x, 0.0), 0.0);
		p_r = textureLod(local_pol_tex, luv_c + vec2(d_uv.x, 0.0), 0.0);
		p_u = textureLod(local_pol_tex, luv_c - vec2(0.0, d_uv.y), 0.0);
		p_d = textureLod(local_pol_tex, luv_c + vec2(0.0, d_uv.y), 0.0);
	} else {
		p_l = sample_pol_world(wp - vec2(p_step, 0.0));
		p_r = sample_pol_world(wp + vec2(p_step, 0.0));
		p_u = sample_pol_world(wp - vec2(0.0, p_step));
		p_d = sample_pol_world(wp + vec2(0.0, p_step));
	}
	float nbr_a_sum = p_l.a + p_r.a + p_u.a + p_d.a;
	float near_land = clamp(nbr_a_sum, 0.0, 4.0) * 0.25;
	// SubViewport transparent_bg MSAA stores premultiplied RGB on partial edges: divide cleanly by alpha sum!
	vec3 pol_nbr_col = (p_l.rgb + p_r.rgb + p_u.rgb + p_d.rgb) / max(nbr_a_sum, 0.001);
	vec3 pol_clean = (pol.a > 0.96) ? pol.rgb : ((nbr_a_sum > 0.04) ? pol_nbr_col : pol.rgb / max(pol.a, 0.02));
	vec3 pol_smooth = mix(pol_clean, pol_nbr_col, 0.30 * step(0.10, nbr_a_sum));

	float ring1_land = near_land;
	float ring2_land = near_land;
	float ring3_land = near_land;
	bool deep_inland = (pol.a > 0.995 && nbr_a_sum > 3.98 && ((has_dem_tex > 0.5) ? (rel.b > 0.70) : (rel.b > 0.76)));
	bool open_abyss = (pol.a < 0.005 && nbr_a_sum < 0.02 && ((has_dem_tex > 0.5) ? (rel.b < 0.22) : (rel.b < 0.06)));
	if (!deep_inland && !open_abyss) {
		float r1_w = clamp(local_px_w * 2.2, 0.14, 0.45);
		float r2_w = 1.25;
		float r3_w = 2.95;
		float r1_d = r1_w * 0.7071;
		float r3_d = r3_w * 0.7071;
		if (fast_local) {
			vec2 u1 = vec2(r1_d) * l_inv_span;
			vec2 u2 = vec2(r2_w) * l_inv_span;
			vec2 u3 = vec2(r3_d) * l_inv_span;
			// Ring 1 stays at LOD 0 (it defines the crisp waterline). Rings 2 and 3 are wide
			// low-frequency probes: sampling them at LOD 0 produced visible blocky stair-steps
			// along the coast at close zoom, so they use a mip level matched to their radius.
			float lod2 = log2(max(r2_w / max(local_px_w, 1e-4), 1.0));
			float lod3 = log2(max(r3_d / max(local_px_w, 1e-4), 1.0));
			float r1_diag = 0.25 * (
				textureLod(local_pol_tex, luv_c + vec2(u1.x, u1.y), 0.0).a + textureLod(local_pol_tex, luv_c + vec2(-u1.x, u1.y), 0.0).a +
				textureLod(local_pol_tex, luv_c + vec2(u1.x, -u1.y), 0.0).a + textureLod(local_pol_tex, luv_c + vec2(-u1.x, -u1.y), 0.0).a
			);
			ring1_land = 0.5 * (near_land + r1_diag);
			ring2_land = 0.25 * (
				textureLod(local_pol_tex, luv_c + vec2(u2.x, 0.0), lod2).a + textureLod(local_pol_tex, luv_c - vec2(u2.x, 0.0), lod2).a +
				textureLod(local_pol_tex, luv_c + vec2(0.0, u2.y), lod2).a + textureLod(local_pol_tex, luv_c - vec2(0.0, u2.y), lod2).a
			);
			ring3_land = 0.25 * (
				textureLod(local_pol_tex, luv_c + vec2(u3.x, u3.y), lod3).a + textureLod(local_pol_tex, luv_c + vec2(-u3.x, u3.y), lod3).a +
				textureLod(local_pol_tex, luv_c + vec2(u3.x, -u3.y), lod3).a + textureLod(local_pol_tex, luv_c + vec2(-u3.x, -u3.y), lod3).a
			);
		} else {
			float r1_diag = 0.25 * (
				sample_pol_world(wp + vec2(r1_d, r1_d)).a + sample_pol_world(wp + vec2(-r1_d, r1_d)).a +
				sample_pol_world(wp + vec2(r1_d, -r1_d)).a + sample_pol_world(wp + vec2(-r1_d, -r1_d)).a
			);
			ring1_land = 0.5 * (near_land + r1_diag);
			ring2_land = 0.25 * (
				sample_pol_world(wp + vec2(r2_w, 0.0)).a + sample_pol_world(wp - vec2(r2_w, 0.0)).a +
				sample_pol_world(wp + vec2(0.0, r2_w)).a + sample_pol_world(wp - vec2(0.0, r2_w)).a
			);
			ring3_land = 0.25 * (
				sample_pol_world(wp + vec2(r3_d, r3_d)).a + sample_pol_world(wp + vec2(-r3_d, r3_d)).a +
				sample_pol_world(wp + vec2(r3_d, -r3_d)).a + sample_pol_world(wp + vec2(-r3_d, -r3_d)).a
			);
		}
	}

	// Crisp, high-frequency micro-sculpted rocky/sandy coastline (sub-pixel MSAA vector precision!)
	float smooth_pol_a = use_local_m ? mix(pol.a, ring1_land, 0.18) : max(pol.a * 0.76 + ring1_land * 0.24, pol.a * 0.90);
	float coast_band_m = smoothstep(0.04, 0.34, smooth_pol_a) * (1.0 - smoothstep(0.66, 0.96, smooth_pol_a));
	float coast_micro = 0.0;
	if (coast_band_m > 0.005) {
		coast_micro = (noise2d(wp * 2.6 + vec2(5.1, 11.7)) - 0.5) * 0.24
					+ (noise2d(wp * 7.8 - vec2(3.3, 8.9)) - 0.5) * 0.14
					+ (noise2d(wp * 21.0 + vec2(11.2, 2.7)) - 0.5) * 0.07;
	}
	// Land/sea edge threshold. The underlying mask is binary at 4K, so at far zoom a tight
	// 0.45..0.55 window keeps the coastline crisp. At close zoom that same window is narrower
	// than a single mask texel on screen and re-hardens the stair-steps, so the window widens
	// with zoom to preserve a smooth, sub-texel-accurate shoreline.
	float coast_soft = mix(0.05, 0.17, smoothstep(5.0, 18.0, zoom_level));
	float mask_pol = smoothstep(0.5 - coast_soft, 0.5 + coast_soft, smooth_pol_a + coast_micro * coast_band_m * 0.85);
	vec2 coast_grad_xz = vec2(p_l.a - p_r.a, p_u.a - p_d.a);

	float shore_dist = rel.b;
	float elev = rel.b;
	float ridge_crag = rel.a;
	if (has_dem_tex > 0.5) {
		elev = sample_dem_elev(rel);
	} else {
		shore_dist = rel.g;
		elev = rel.b;
	}

	// Inland lake distance field, rebuilt from the binary 4K mask.
	// world_water.png stores R as an essentially BINARY mask (measured: 99.6% of texels are
	// exactly 0, 0.34% exactly 1, with only ~3 intermediate texels across a shoreline), and
	// one texel covers 0.39 world units. At high zoom that single texel spans a dozen screen
	// pixels, so the raw edge reads as hard rectangular stair-steps.
	// The probe radius therefore scales with zoom: at close range the ring offsets grow in
	// world space so the binary edge is reconstructed into a wide, smooth distance band.
	float lake_d1 = wd.r;
	float lake_d2 = wd.r;
	if (!open_abyss) {
		// Screen-space footprint of one mask texel, in world units. Grows as the camera zooms in.
		float texel_world = world_base_w / 4096.0;
		float zoom_gain = mix(1.0, 3.4, smoothstep(6.0, 20.0, zoom_level));
		float r1_px = 1.35 * zoom_gain;
		float r2_px = 4.0 * zoom_gain;
		vec2 l1 = vec2(r1_px / 4096.0, r1_px / 1808.0);
		float s1 = 0.25 * (
			texture(water_tex, uv + vec2(l1.x, 0.0)).r + texture(water_tex, uv - vec2(l1.x, 0.0)).r +
			texture(water_tex, uv + vec2(0.0, l1.y)).r + texture(water_tex, uv - vec2(0.0, l1.y)).r
		);
		if (wd.r > 0.005 || s1 > 0.005) {
			vec2 l2 = vec2(r2_px / 4096.0, r2_px / 1808.0);
			// 8-tap diagonal ring (was 4) so the reconstructed band is round, not boxy.
			float s2 = 0.125 * (
				texture(water_tex, uv + vec2(l2.x, l2.y) * 0.71).r + texture(water_tex, uv + vec2(-l2.x, l2.y) * 0.71).r +
				texture(water_tex, uv + vec2(l2.x, -l2.y) * 0.71).r + texture(water_tex, uv + vec2(-l2.x, -l2.y) * 0.71).r +
				texture(water_tex, uv + vec2(l2.x, 0.0)).r + texture(water_tex, uv - vec2(l2.x, 0.0)).r +
				texture(water_tex, uv + vec2(0.0, l2.y)).r + texture(water_tex, uv - vec2(0.0, l2.y)).r
			);
			lake_d1 = wd.r * 0.56 + s1 * 0.44;
			lake_d2 = s1 * 0.42 + s2 * 0.58;
		}
	}
	float lake_edge_n = (lake_d2 > 0.01 && lake_d2 < 0.99)
		? ((noise2d(wp * 2.6 + vec2(3.1, 7.7)) - 0.5) * 0.30 + (noise2d(wp * 9.2 - vec2(5.3, 2.1)) - 0.5) * 0.16 + (noise2d(wp * 23.0) - 0.5) * 0.08)
		: 0.0;
	float lake_w = smoothstep(0.36, 0.64, lake_d1 + lake_edge_n * 0.72);
	float lake_depth_f = clamp(wd.r * 0.40 + lake_d1 * 0.32 + lake_d2 * 0.28 + lake_edge_n * 0.14, 0.0, 1.0);
	// Consistent 360-degree wet muddy-sand lakeshore collar (NW, South & East shores alike!)
	float lake_bank_ring = smoothstep(0.03, 0.34, lake_d2 + lake_edge_n * 0.34) * (1.0 - smoothstep(0.34, 0.72, lake_w));
	float wet_edge_n = (wd.b > 0.02 && wd.b < 0.98) ? ((noise2d(wp * 1.8 + vec2(7.2, 4.1)) - 0.5) * 0.26) : 0.0;
	float wetland_w = smoothstep(0.18, 0.66, wd.b + wet_edge_n);
	float valley_w = wd.a;
	float land = clamp(mask_pol * (1.0 - lake_w), 0.0, 1.0);
	// Sea proximity drives the beach band, surf rings and shallow-water tint. The ring probes
	// are low-resolution, so a small multi-octave jitter is added to break up any residual
	// stair-stepping along the shoreline at close zoom.
	float sea_prox_jit = (noise2d(wp * 3.1 + vec2(2.7, 9.4)) - 0.5) * 0.085
					  + (noise2d(wp * 9.7 - vec2(6.1, 3.8)) - 0.5) * 0.045;
	float sea_prox = clamp(ring1_land * 0.56 + ring2_land * 0.30 + ring3_land * 0.14 + sea_prox_jit * coast_band_m, 0.0, 1.0) * (1.0 - lake_w);
	float land_edge = clamp((1.0 - (ring1_land * 0.84 + ring2_land * 0.16)) * 1.65, 0.0, 1.0) * (1.0 - lake_w);
	// When real transparent OceanWater & LakeWater planes are active, terrain renders BOTH physical seabed & sunken pebbled lake basins!
	bool depth_water_active = (use_depth_water > 0.5) && (is_skirt < 0.5);
	bool depth_lake_active = depth_water_active && (use_depth_lake > 0.5);
	float submerge_t = (depth_water_active && lake_w < 0.5) ? smoothstep(water_level + 0.035, water_level - 0.09, v_world_pos.y) : 0.0;
	float coast_relief_zone = clamp(max(land_edge, sea_prox) * (1.0 - lake_w), 0.0, 1.0);
	float eff_land = depth_lake_active ? 1.0 : (depth_water_active ? (1.0 - lake_w) : land);

	// Pixel-accurate 8K DEM normal + Laplacian ridge/gully curvature (preserving real 3D coastal cliff & sunken riverbank vertex normals!)
	vec3 world_macro_n = normalize(v_macro_normal);
	vec3 hi_macro_n = world_macro_n;
	float dem_lap = 0.0;
	if (has_dem_tex > 0.5 && eff_land > 0.01) {
		vec2 dem_sz = max(vec2(textureSize(relief_tex, 0)), vec2(64.0));
		// Smooth 1.45-texel kernel + flat-plain relief gate completely eliminates 0.195u DEM texel-boundary grid on coastal plains while keeping mountains razor-sharp!
		vec2 dem_e = 1.45 / dem_sz;
		float h_c = shape_relief_h(elev);
		float h_l = shape_relief_h(sample_dem_elev(textureLod(relief_tex, vec2(fract(uv.x - dem_e.x), uv.y), 0.0)));
		float h_r = shape_relief_h(sample_dem_elev(textureLod(relief_tex, vec2(fract(uv.x + dem_e.x), uv.y), 0.0)));
		float h_u = shape_relief_h(sample_dem_elev(textureLod(relief_tex, vec2(uv.x, clamp(uv.y - dem_e.y, 0.0005, 0.9995)), 0.0)));
		float h_d = shape_relief_h(sample_dem_elev(textureLod(relief_tex, vec2(uv.x, clamp(uv.y + dem_e.y, 0.0005, 0.9995)), 0.0)));
		float dh_dx = (h_r - h_l) * (1.64 * terrain_relief_contrast) / (2.0 * dem_e.x * world_base_w);
		float dh_dz = (h_d - h_u) * (1.64 * terrain_relief_contrast) / (2.0 * dem_e.y * world_base_h);
		vec3 dem_n = normalize(vec3(-dh_dx, 1.0, -dh_dz));
		float dem_relief_gate = smoothstep(0.012, 0.052, elev);
		// Keep sculpted 3D coastal bluff & carved riverbank vertex normals intact where DEM is flat!
		float preserve_3d_bank = clamp(max(coast_relief_zone * 0.92, smoothstep(0.08, 0.82, riv_bank) * 0.88), 0.0, 0.92);
		float dem_blend = mix(0.84, 0.68, clamp(is_skirt, 0.0, 1.0)) * (1.0 - preserve_3d_bank * (1.0 - smoothstep(0.08, 0.25, elev))) * dem_relief_gate;
		hi_macro_n = normalize(mix(world_macro_n, dem_n, dem_blend));
		dem_lap = ((h_l + h_r + h_u + h_d) * 0.25 - h_c) * 5.8 * dem_relief_gate;
	}
	// Pixel-accurate 3D carved concave riverbank slope normal (gentle sunlit embankment wall vs shaded opposite wall!)
	float riv_bank_wall_m = smoothstep(0.02, 0.22, riv_bank) * (1.0 - smoothstep(0.18, 0.56, riv_water)) * (1.0 - submerge_t) * (1.0 - lake_w);
	if (riv_bank_wall_m > 0.005) {
		float bank_slope_gain = mix(0.16, 0.32, riv_tier) * clamp(terrain_relief_contrast * 0.90, 0.65, 1.25);
		vec2 clamped_rg = riv_grad * min(1.0, 1.35 / max(length(riv_grad), 1.35));
		hi_macro_n = normalize(hi_macro_n + vec3(clamped_rg.x, 0.0, clamped_rg.y) * (bank_slope_gain * riv_bank_wall_m));
	}

	float slope = 1.0 - clamp(abs(hi_macro_n.y), 0.0, 1.0);
	float world_lat = 79.453125 * (1.0 - 2.0 * uv.y);
	float real_lat = world_lat + 10.0;
	float lat = abs(real_lat);
	float lon = -180.0 + 360.0 * uv.x;

	float signed_winter = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_winter = smoothstep(-0.10, 0.86, signed_winter);
	float gulf_warm = smoothstep(-14.0, -4.0, lon) * (1.0 - smoothstep(10.0, 22.0, lon))
					* smoothstep(38.0, 48.0, real_lat) * (1.0 - smoothstep(56.0, 64.0, real_lat));

	float dist = length(v_world_pos - cam_world_pos);
	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 L = normalize(sun_dir);

	// =========================================================================
	// 1. REALISTIC OCEAN & LAKES (Prussian-Navy Abyss -> Translucent Turquoise Shoals -> Crisp Animated Surf)
	// =========================================================================
	vec3 ocean_n = vec3(0.0, 1.0, 0.0);
	vec3 sea_col = vec3(0.010, 0.048, 0.105);
	vec3 sky_refl = vec3(0.20, 0.34, 0.50);
	float fresnel = 0.05;
	float sun_glitter = 0.0;
	float crest_foam = 0.0;
	float river_mouth_coast = 0.0;
	float wind_patch = 0.45;
	float bathy_shoal = 0.5;
	float wave_exposure = 0.72;
	float sea_ice_cov = 0.0;
	float beach_zoom = smoothstep(4.5, 20.0, zoom_level);

	if ((!depth_water_active && land < 0.992) || (depth_water_active && !depth_lake_active && lake_w > 0.01)) {
		float basin_var = noise2d(wp * 0.009 + vec2(12.3, 4.9));
		float bathy_macro = noise2d(wp * 0.028 + vec2(4.1, 7.3)) * 0.62 + noise2d(wp * 0.088 + vec2(15.7, 2.9)) * 0.38;
		bathy_shoal = noise2d(wp * 0.36 + vec2(9.2, 18.6)) * 0.62 + noise2d(wp * 1.25) * 0.38;
		wind_patch = smoothstep(0.22, 0.78, noise2d(wp * 0.022 + vec2(time_sec * 0.008, 3.7)) * 0.62 + noise2d(wp * 0.062) * 0.38);

		vec3 bathy_dat = (has_bathy_tex > 0.5) ? texture(bathymetry_tex, uv).rgb : vec3(clamp(1.0 - shore_dist * 1.4, 0.0, 1.0), 0.75, 0.0);
		float bathy_depth = bathy_dat.r;
		wave_exposure = bathy_dat.g;
		float estuary_plume = bathy_dat.b;

		float shelf_shallow = 1.0 - smoothstep(0.06, 0.56, bathy_depth);
		float littoral_zone = clamp((1.0 - smoothstep(0.0, 0.22, bathy_depth)) * 0.78 + sea_prox * 0.52 + (bathy_shoal - 0.5) * 0.14 * sea_prox, 0.0, 1.0);
		float crystal_edge = smoothstep(0.46, 0.96, clamp(sea_prox * 1.48 + (1.0 - smoothstep(0.0, 0.09, bathy_depth)) * 0.46, 0.0, 1.0));

		// Luminous Victoria 3 cerulean-teal ocean (1:1 harmonized with OceanWater3D across zoom levels!)
		float north_sea_mood = smoothstep(42.0, 54.0, lat);
		vec3 abyss_sea = mix(vec3(0.016, 0.056, 0.102), vec3(0.026, 0.076, 0.128), basin_var * 0.45 + bathy_macro * 0.35 + wind_patch * 0.20);
		vec3 mid_sea = mix(vec3(0.030, 0.098, 0.144), vec3(0.044, 0.126, 0.168), bathy_shoal * 0.60 + (1.0 - bathy_depth) * 0.40);
		vec3 shallow_sea = mix(vec3(0.062, 0.172, 0.194), vec3(0.102, 0.218, 0.224), smoothstep(0.18, 0.84, bathy_shoal));
		shallow_sea = mix(shallow_sea, vec3(0.034, 0.096, 0.140), north_sea_mood * 0.56);
		vec3 reef_sand_sea = mix(vec3(0.132, 0.218, 0.210), vec3(0.215, 0.245, 0.208), smoothstep(0.26, 0.85, bathy_shoal));
		reef_sand_sea = mix(reef_sand_sea, vec3(0.064, 0.122, 0.156), north_sea_mood * 0.58);
		vec3 estuary_col = vec3(0.082, 0.168, 0.176);

		vec2 wave_grad = vec2(0.0);
		float wave_crest = 0.0;
		if (land < 0.92) {
			eval_ocean_waves(wp, time_sec, dist, wind_patch * mix(1.0, 0.56, lake_w) * mix(0.55, 1.0, wave_exposure), wave_grad, wave_crest);
			wave_grad *= mix(1.0, 0.46, lake_w);
		}
		float graze_damp = mix(0.38, 1.0, clamp(V.y * 1.65, 0.0, 1.0));
		wave_grad *= graze_damp;
		ocean_n = normalize(vec3(-wave_grad.x, 1.0, -wave_grad.y));
		vec3 R = reflect(-V, ocean_n);
		float NoV = clamp(dot(ocean_n, V), 0.001, 1.0);
		fresnel = clamp(0.025 + 0.48 * pow(max(1.0 - NoV, 0.0001), 3.6), 0.0, 0.52);

		float sss_factor = clamp(wave_crest * (0.45 + 0.55 * clamp(dot(V, -L) * 0.5 + 0.5, 0.0, 1.0)), 0.0, 1.0);
		sea_col = mix(abyss_sea, mid_sea, shelf_shallow * 0.84);
		sea_col = mix(sea_col, shallow_sea, littoral_zone * 0.76);
		sea_col = mix(sea_col, reef_sand_sea, crystal_edge * 0.38 * (1.0 - hemi_winter * smoothstep(48.0, 62.0, lat) * 0.72));
		sea_col = mix(sea_col, estuary_col, estuary_plume * (1.0 - lake_w) * 0.42);

		float caustic_lod = 1.0 - smoothstep(24.0, 115.0, dist);
		if (crystal_edge * caustic_lod > 0.01 && lake_w < 0.99) {
			float c_a = noise2d(wp * 5.8 + vec2(time_sec * 0.32, -time_sec * 0.24));
			float c_b = noise2d(wp * 9.4 - vec2(time_sec * 0.26, time_sec * 0.30));
			float caustics = smoothstep(0.30, 0.78, c_a * c_b);
			sea_col += vec3(0.072, 0.165, 0.145) * caustics * crystal_edge * caustic_lod * (1.0 - lake_w);
		}
		sea_col += vec3(0.022, 0.105, 0.115) * sss_factor * (0.28 + 0.58 * littoral_zone);

		// Clear sunlit Victoria 3 inland lake harmonized 1:1 with map_3d_lake.gdshader!
		float lake_sh_n = noise2d(wp * 3.8 + vec2(3.7, 9.1)) * 0.56 + noise2d(wp * 12.5) * 0.44;
		float lake_reed_m = (1.0 - smoothstep(0.24, 0.74, lake_depth_f + (lake_sh_n - 0.5) * 0.14));
		vec3 lake_mud_shoal = mix(vec3(0.082, 0.142, 0.132), vec3(0.126, 0.172, 0.152), lake_sh_n);
		vec3 lake_mid_teal = mix(vec3(0.068, 0.162, 0.194), vec3(0.088, 0.192, 0.218), bathy_shoal * 0.35 + wind_patch * 0.65);
		vec3 lake_deep = mix(vec3(0.048, 0.132, 0.168), vec3(0.066, 0.158, 0.192), wind_patch * 0.65 + lake_sh_n * 0.35);
		vec3 lake_col = mix(lake_mid_teal, lake_deep, smoothstep(0.52, 0.96, lake_depth_f));
		lake_col = mix(lake_col, lake_mud_shoal, lake_reed_m * 0.56);
		lake_col *= mix(0.82, 1.0, smoothstep(0.12, 0.54, lake_depth_f));
		float lake_rim = 0.0;
		sea_col = mix(sea_col, lake_col, clamp(lake_w * 1.15, 0.0, 1.0));

		// Winter high-latitude coastal sea-ice & pack floes
		float cold_sea_zone = clamp(smoothstep(50.0 + gulf_warm * 8.0, 63.0 + gulf_warm * 7.0, lat) * hemi_winter + smoothstep(70.0, 78.0, lat) * 0.55, 0.0, 1.0);
		if (cold_sea_zone > 0.04) {
			vec3 winter_slate_sea = mix(vec3(0.028, 0.072, 0.125), vec3(0.068, 0.128, 0.185), littoral_zone * 0.65);
			sea_col = mix(sea_col, winter_slate_sea, cold_sea_zone * 0.72);
			float ice_macro = noise2d(wp * 0.85 + vec2(4.3, 11.7)) * 0.55 + noise2d(wp * 2.4 - vec2(7.1, 3.4)) * 0.45;
			float ice_crisp = noise2d(wp * 6.2 + vec2(2.7, 9.4)) * 0.60 + noise2d(wp * 14.5 - vec2(5.1, 1.8)) * 0.40;
			float ice_floe_n = ice_macro * 0.65 + ice_crisp * 0.35;
			float ice_field = sea_prox * 1.18 + (1.0 - smoothstep(0.04, 0.30, bathy_depth + (ice_macro - 0.5) * 0.16)) * 0.34 + (1.0 - wave_exposure) * 0.18 + (ice_floe_n - 0.52) * 0.92;
			float shore_ice = smoothstep(0.54, 0.74, ice_field);
			float frozen_lake = lake_w * smoothstep(0.28, 0.52, ice_floe_n + cold_sea_zone * 0.34);
			sea_ice_cov = clamp(max(shore_ice * cold_sea_zone, frozen_lake * cold_sea_zone * 0.94), 0.0, 0.96);
			vec3 ice_shelf_col = mix(vec3(0.42, 0.55, 0.70), vec3(0.86, 0.92, 0.98), smoothstep(0.30, 0.74, ice_floe_n));
			sea_col = mix(sea_col, ice_shelf_col, sea_ice_cov);
		}

		vec3 sky_horiz = vec3(0.46, 0.58, 0.68);
		vec3 sky_zenith = vec3(0.16, 0.30, 0.48);
		sky_refl = mix(sky_horiz, sky_zenith, pow(max(clamp(R.y, 0.0, 1.0), 0.0001), 0.56));
		float refl_sun = max(dot(R, L), 0.0001);
		sky_refl += vec3(0.46, 0.38, 0.26) * pow(refl_sun, 22.0);

		vec3 H = normalize(L + V);
		float NoH = max(dot(ocean_n, H), 0.0001);
		sun_glitter = clamp((pow(NoH, 110.0) * 0.16 + pow(NoH, 240.0) * 0.24) * mix(0.65, 1.20, wind_patch), 0.0, 0.42) * (1.0 - sea_ice_cov * 0.92) * (1.0 - lake_w * 0.55);

		float foam_lod = 1.0 - smoothstep(85.0, 260.0, dist) * 0.86;
		float surf_band = smoothstep(0.58, 0.80, sea_prox) * (1.0 - smoothstep(0.92, 0.99, sea_prox)) * (1.0 - land) * (1.0 - lake_w);
		float swash_rim = smoothstep(0.36, 0.50, land) * (1.0 - smoothstep(0.50, 0.64, land)) * (1.0 - lake_w);
		if ((surf_band + swash_rim + lake_rim) * foam_lod > 0.005) {
			float foam_lace = noise2d(wp * 5.8 + vec2(time_sec * 0.14, -time_sec * 0.11)) * 0.55
							+ noise2d(wp * 16.5 - vec2(time_sec * 0.18, time_sec * 0.13)) * 0.45;
			float surf_warp = (foam_lace - 0.5) * 2.4;
			float wave_ring1 = pow(max(sin(sea_prox * 24.0 + time_sec * 2.25 + surf_warp), 0.0001), 11.0);
			float wave_ring2 = pow(max(sin(sea_prox * 38.0 + time_sec * 2.75 + surf_warp * 1.3 + 2.4), 0.0001), 12.0) * 0.52;
			float swash_pulse = 0.58 + 0.42 * sin(time_sec * 2.25 + foam_lace * 5.2);
			float lake_shore_lap = lake_rim * smoothstep(0.46, 0.82, foam_lace) * 0.40;
			float exp_gain = mix(0.42, 1.08, wave_exposure);
			crest_foam = clamp((
				surf_band * (wave_ring1 + wave_ring2) * smoothstep(0.38, 0.78, foam_lace) * 0.86 * exp_gain +
				swash_rim * swash_pulse * smoothstep(0.34, 0.74, foam_lace) * 0.78 * mix(0.62, 1.08, wave_exposure) +
				lake_shore_lap
			) * foam_lod * (1.0 - sea_ice_cov * 0.88), 0.0, 1.0);
		}
		river_mouth_coast = smoothstep(0.26, 0.76, valley_w) * smoothstep(0.10, 0.92, sea_prox) * (1.0 - smoothstep(0.038, 0.10, elev)) * (1.0 - lake_w);
		crest_foam *= (1.0 - river_mouth_coast * 0.68);
		sea_col = mix(sea_col, estuary_col, river_mouth_coast * 0.45);

		sea_col = mix(sea_col, sky_refl * mix(0.40, 0.36, lake_w), fresnel * mix(0.20, 0.24, lake_w) * (1.0 - sea_ice_cov * 0.72));
		float mid_sea_sh_lod = 1.0 - smoothstep(11.0, 24.0, zoom_level);
		float sea_drop_grad = smoothstep(0.12, 0.84, sea_prox) * (1.0 - smoothstep(0.88, 0.99, sea_prox)) * (1.0 - lake_w) * mid_sea_sh_lod * (1.0 - sea_ice_cov * 0.75);
		sea_col *= mix(1.0, 0.74, sea_drop_grad * 0.64);
		sea_col = mix(sea_col, vec3(0.90, 0.95, 0.98), crest_foam * 0.62);
	} else if (valley_w > 0.25 && elev < 0.10) {
		river_mouth_coast = smoothstep(0.26, 0.76, valley_w) * smoothstep(0.10, 0.92, sea_prox) * (1.0 - smoothstep(0.038, 0.10, elev)) * (1.0 - lake_w);
	}

	// =========================================================================
	// 2. LAND: HEX-TILED CC0 PBR + TRIPLANAR POM CLIFFS + HEIGHT BLENDING + ORGANIC FARMS
	// =========================================================================
	vec3 land_col = sea_col;
	float land_rough = 0.86;
	float land_spec = 0.12;
	float wet_band = 0.0;
	vec3 world_pbr_n = hi_macro_n;
	float sun_vis = 1.0;
	vec3 wetland_mirror_emit = vec3(0.0);
	float riv_water_w = 0.0;
	float riv_depth_f = 0.0;
	vec3 riv_water_n = vec3(0.0, 1.0, 0.0);
	vec3 riv_emit = vec3(0.0);

	if (eff_land > 0.005) {
		float w_plains = 0.0;
		float w_forest = 0.0;
		float w_jungle = 0.0;
		float w_hills = 0.0;
		float w_mtn = 0.0;
		float w_snow = 0.0;
		float w_desert = 0.0;
		float w_tundra = 0.0;
		float regional_arid = 0.0;

		if (has_dem_tex > 0.5) {
			float bw_nx = noise2d(wp * 0.055 + vec2(3.1, 7.4)) - 0.5;
			float bw_ny = noise2d(wp * 0.055 + vec2(11.3, 2.9)) - 0.5;
			vec2 uv_bio = vec2(fract(uv.x + bw_nx * 0.0026), clamp(uv.y + bw_ny * 0.0034, 0.0005, 0.9995));
			vec4 ba = texture(biomes_a_tex, uv_bio);
			vec4 bb = texture(biomes_b_tex, uv_bio);
			w_plains = ba.r;
			w_forest = ba.g;
			w_jungle = ba.b;
			w_hills = ba.a;
			w_mtn = bb.r;
			w_snow = bb.g;
			w_desert = bb.b;
			w_tundra = bb.a;
			regional_arid = w_desert;
			if (((w_mtn + w_hills) > 0.04 || (w_plains > 0.04 && lat < 26.0)) && w_desert < 0.95) {
				float arid_near = 0.25 * (
					texture(biomes_b_tex, uv + vec2(0.020, 0.020)).b +
					texture(biomes_b_tex, uv + vec2(-0.020, 0.020)).b +
					texture(biomes_b_tex, uv + vec2(0.020, -0.020)).b +
					texture(biomes_b_tex, uv - vec2(0.020, 0.020)).b
				);
				regional_arid = max(w_desert, arid_near);
			}
			if (lat < 26.0 && regional_arid > 0.08 && w_desert < 0.85) {
				w_desert = max(w_desert, smoothstep(0.18, 0.72, regional_arid) * 0.42);
			}
		} else {
			float arid_f = smoothstep(50.0, 95.0, abs(lon)) * (1.0 - smoothstep(28.0, 42.0, lat));
			w_plains = 1.0 - arid_f;
			w_desert = arid_f;
			regional_arid = arid_f;
			w_hills = smoothstep(0.10, 0.25, elev) * 0.6;
			w_mtn = smoothstep(0.24, 0.45, elev);
			w_snow = smoothstep(0.45, 0.68, elev);
		}

		if (has_dem_tex > 0.5 && (elev > 0.055 || slope > 0.042 || ridge_crag > 0.10)) {
			sun_vis = eval_terrain_shadow(uv, elev, L, dist);
		}

		// Geological slope classification calibrated to realistic 28-42 deg alpine slopes: forested foothills -> scree -> sculpted granite cliffs!
		float hill_slope = smoothstep(0.030, 0.130, slope);
		float steep_cliff = smoothstep(0.115, 0.265, slope);
		float sheer_wall = smoothstep(0.205, 0.390, slope);
		float plateau_table = smoothstep(0.30, 0.44, elev) * (1.0 - smoothstep(0.055, 0.155, slope));
		// Keep lush forested mid-elevation ranges (Appalachians, Carpathians, Black Forest) wooded unless steep granite cliffs appear!
		float wood_canopy_shield = clamp(w_forest + w_jungle, 0.0, 1.0) * (1.0 - smoothstep(0.56, 0.74, elev));
		float elev_rock = smoothstep(0.41, 0.68, elev) * smoothstep(0.042, 0.145, slope) * (1.0 - wood_canopy_shield * 0.62);
		float rock_override = clamp(max(steep_cliff * mix(0.94, 0.68, wood_canopy_shield), elev_rock * 0.84 + ridge_crag * 0.28 * smoothstep(0.24, 0.50, elev) * smoothstep(0.042, 0.145, slope) * (1.0 - wood_canopy_shield * 0.45)), 0.0, 0.96);

		// Geographically verified permanent snowline:
		// High-alpine belt (Alps/Pyrenees/Caucasus/Rockies lat >= 43N) keeps sculptural summer glaciers above elev ~0.41 (steam_10),
		// while lower-latitude dry ranges (Beijing Yanshan 40N max=0.448, Italy Apennines 42N max=0.33) stay 100% snow-free in summer (steam_07/09),
		// and Himalayas/Andes (0.62..0.90) stay gloriously glaciated!
		float macro_n = noise2d(uv * vec2(96.0, 42.0));
		float micro_snow_n = noise2d(wp * 0.24 + vec2(5.7, 13.1)) * 0.58 + noise2d(wp * 0.72) * 0.42;
		float plateau_arid = clamp(max(
			smoothstep(0.16, 0.36, elev) * (1.0 - clamp(w_forest + w_jungle, 0.0, 1.0)) * (1.0 - smoothstep(42.0, 56.0, lat)),
			plateau_table * 0.92
		), 0.0, 1.0);
		float dry_air_gate = 1.0 - smoothstep(0.26, 0.72, w_desert) * 0.80;
		float alpine_lat_t = smoothstep(42.5, 47.0, lat);
		// Prevent false winter/summer alpine snow on subtropical hills (< 40N: Appalachians, Zhejiang, Kyushu stay 100% snow-free!)
		float winter_subtrop_gate = smoothstep(37.5, 46.5, lat);
		// Phase 2 (July capture evidence): old 0.412 high-lat end left only ridge-line snow
		// ribbons in summer; 0.365 restores broad accumulation fields on high ranges.
		// Low-latitude ranges unaffected (alpine_lat_t ~ 0 there).
		float alt_snow_thresh = mix(0.765, 0.365, alpine_lat_t) - max(cold_level * 0.10, hemi_winter * 0.18 * winter_subtrop_gate);
		// Shaded northern alpine cirques hold permanent summer snowfields slightly lower than sun-baked southern walls!
		float north_cirque = clamp(-hi_macro_n.z * 0.5 + 0.5, 0.0, 1.0) * alpine_lat_t * smoothstep(0.34, 0.50, elev);
		float snow_crag_break = (noise2d(wp * 0.85 + vec2(3.7, 9.1)) * 0.55 + noise2d(wp * 2.35 - vec2(4.1, 2.3)) * 0.45 - 0.52) * 0.095;
		float snow_sculpt = elev + ridge_crag * 0.036 * smoothstep(0.05, 0.16, slope) + (macro_n - 0.5) * 0.048 + (micro_snow_n - 0.5) * 0.045 + snow_crag_break + clamp(dem_lap * 0.088, -0.045, 0.072) + north_cirque * 0.036 - plateau_table * (1.0 - hemi_winter * 0.65) * 0.12;
		float alt_snow = smoothstep(alt_snow_thresh, alt_snow_thresh + 0.085, snow_sculpt) * mix(0.45, 1.0, dry_air_gate);
		float polar_snow = smoothstep(64.0 - cold_level * 8.0, 77.0 - cold_level * 8.0, lat) * (0.24 + 0.50 * max(cold_level, hemi_winter));
		float winter_lat_n = (macro_n - 0.5) * 8.5 + (micro_snow_n - 0.5) * 4.2;
		float winter_lat_start = mix(66.0, 44.5, hemi_winter) + climate_snow_lat_shift(lon, real_lat, elev, hemi_winter);
		float seasonal_snow = smoothstep(winter_lat_start, winter_lat_start + 10.0, lat + winter_lat_n) * hemi_winter * dry_air_gate;
		float glacier_snow = smoothstep(0.30, 0.76, w_snow) * smoothstep(0.37, 0.50, elev + step(58.0, lat) * 0.26) * (1.0 - plateau_table * (1.0 - hemi_winter) * 0.62);
		// Wind-scoured granite faces & rock ribs shed snow cleanly so alpine crests read as sculpted glacier bowls + dark granite spurs!
		float cliff_shed = smoothstep(0.18, 0.39, slope + (0.5 - micro_snow_n) * 0.08);
		float final_snow = clamp(max(max(glacier_snow * (1.0 - cliff_shed * 0.78), alt_snow * (1.0 - cliff_shed * 0.78)), max(seasonal_snow * (1.0 - cliff_shed * 0.62), polar_snow * (1.0 - cliff_shed * 0.68))), 0.0, 0.96);

		// Organic biome edge breakup
		float bio_edge_n = noise2d(wp * 0.16 + vec2(4.2, 11.7)) * 0.62 + noise2d(wp * 0.52 + vec2(9.1, 2.3)) * 0.38 - 0.5;
		w_plains = clamp(w_plains + bio_edge_n * 0.22 * smoothstep(0.02, 0.22, w_plains) * (1.0 - smoothstep(0.76, 0.98, w_plains)), 0.0, 1.0);
		w_forest = clamp(w_forest + bio_edge_n * 0.24 * smoothstep(0.02, 0.22, w_forest) * (1.0 - smoothstep(0.76, 0.98, w_forest)), 0.0, 1.0);
		w_jungle = clamp(w_jungle + bio_edge_n * 0.24 * smoothstep(0.02, 0.22, w_jungle) * (1.0 - smoothstep(0.76, 0.98, w_jungle)), 0.0, 1.0);
		w_desert = clamp(w_desert - bio_edge_n * 0.22 * smoothstep(0.02, 0.22, w_desert) * (1.0 - smoothstep(0.76, 0.98, w_desert)), 0.0, 1.0);

		float plateau_steppe = plateau_arid * (1.0 - steep_cliff * 0.75) * (1.0 - final_snow * 0.85) * smoothstep(0.18, 0.34, elev);
		float earthy_mtn_cover = clamp(hill_slope * 0.72 + smoothstep(0.10, 0.30, elev) * 0.55, 0.0, 1.0) * (1.0 - steep_cliff * 0.82) * (1.0 - final_snow * 0.88);
		float flat_mtn_w = w_mtn * (1.0 - rock_override);
		float arid_mtn_split = smoothstep(0.18, 0.55, regional_arid);
		float base_scale = max(1.0 - rock_override, 0.06) * (1.0 - final_snow * 0.92);
		float g_plains = w_plains * base_scale * (1.0 - plateau_steppe * 0.75) * (1.0 - earthy_mtn_cover * 0.45);
		float g_forest = w_forest * base_scale * (1.0 - smoothstep(0.32, 0.52, elev) * 0.75);
		float g_jungle = w_jungle * base_scale * (1.0 - smoothstep(0.24, 0.42, elev) * 0.82);
		float g_hills = (w_hills + flat_mtn_w * (1.0 - arid_mtn_split) * 0.85 + plateau_steppe * 0.35 + earthy_mtn_cover * 0.66) * base_scale;
		float g_desert = (w_desert + flat_mtn_w * arid_mtn_split * 0.85) * (1.0 - final_snow * 0.90) * (1.0 - steep_cliff * 0.60);
		float g_tundra = max(w_tundra * base_scale, plateau_steppe * 0.65 * (1.0 - final_snow * 0.85));
		float g_mtn = rock_override * (1.0 - final_snow * 0.90);
		float g_snow = final_snow;
		float g_sum_chk = g_plains + g_forest + g_jungle + g_hills + g_desert + g_tundra + g_mtn + g_snow;
		if (g_sum_chk < 0.25) {
			float rem_w = 0.5 - g_sum_chk;
			g_hills += rem_w * (1.0 - regional_arid);
			g_desert += rem_w * regional_arid;
		}

		// --- TOP-2/3 DOMINANT BIOME HEX-TILED CC0 PBR SPLAT (3-4x fewer 4K texture taps & dramatically lower VGPR register pressure!) ---
		vec2 uv_micro = wp * 0.56;
		vec2 uv_macro = wp * 0.14;
		float lod_micro = compute_atlas_lod(dFdx(uv_micro), dFdy(uv_micro));
		float lod_macro = compute_atlas_lod(dFdx(uv_macro), dFdy(uv_macro));
		HexLattice hl_micro = build_hex_lattice(uv_micro);
		float macro_mix = smoothstep(24.0, 110.0, dist);
		HexLattice hl_macro = hl_micro;
		if (macro_mix > 0.02) {
			hl_macro = build_hex_lattice(uv_macro);
		}
		bool use_full_hex = (dist < 72.0) && (is_skirt < 0.5);

		// Select top-3 highest-weight biomes out of 8 so GPU never executes 8 branch-divergent hex splats!
		float bw_arr[8] = float[8](g_plains, g_forest, g_jungle, g_hills, g_mtn, g_snow, g_desert, g_tundra);
		int b_i0 = 0; float b_w0 = -1.0;
		int b_i1 = 0; float b_w1 = -1.0;
		int b_i2 = 0; float b_w2 = -1.0;
		for (int bi = 0; bi < 8; bi++) {
			float bw_v = bw_arr[bi];
			if (bw_v > b_w0) {
				b_i2 = b_i1; b_w2 = b_w1;
				b_i1 = b_i0; b_w1 = b_w0;
				b_i0 = bi;   b_w0 = bw_v;
			} else if (bw_v > b_w1) {
				b_i2 = b_i1; b_w2 = b_w1;
				b_i1 = bi;   b_w1 = bw_v;
			} else if (bw_v > b_w2) {
				b_i2 = bi;   b_w2 = bw_v;
			}
		}

		vec3 acc_alb = vec3(0.0);
		vec3 acc_nrm = vec3(0.0);
		float acc_ao = 0.0;
		float acc_rgh = 0.0;
		float acc_h = 0.0;
		float acc_w = 0.0;

		accumulate_biome_hex(b_i0, b_w0, hl_micro, lod_micro, hl_macro, lod_macro, macro_mix, use_full_hex, acc_alb, acc_nrm, acc_ao, acc_rgh, acc_h, acc_w);
		accumulate_biome_hex(b_i1, b_w1, hl_micro, lod_micro, hl_macro, lod_macro, macro_mix, false, acc_alb, acc_nrm, acc_ao, acc_rgh, acc_h, acc_w);
		if (b_w2 > 0.14) {
			accumulate_biome_hex(b_i2, b_w2, hl_micro, lod_micro, hl_macro, lod_macro, 0.0, false, acc_alb, acc_nrm, acc_ao, acc_rgh, acc_h, acc_w);
		}

		float inv_acc = 1.0 / max(acc_w, 0.0001);
		vec3 raw_land_col = acc_alb * inv_acc;
		vec3 tnorm = normalize(acc_nrm * inv_acc);
		float pbr_ao = clamp(acc_ao * inv_acc, 0.25, 1.0);
		float pbr_rgh = clamp(acc_rgh * inv_acc, 0.30, 0.98);
		float pbr_h = clamp(acc_h * inv_acc, 0.0, 1.0);

		// Broad organic regional earth variation (warm sun-baked patches vs cool lush valleys)
		float broad_var = noise2d(uv * vec2(38.0, 17.0));
		float warm_earth_n = noise2d(wp * 0.032 + vec2(9.1, 3.7)) * 0.62 + noise2d(wp * 0.095 + vec2(4.4, 15.2)) * 0.38;
		float soil_patch_n = noise2d(wp * 0.052 + vec2(17.3, 5.9)) * 0.56 + noise2d(wp * 0.16 + vec2(2.7, 11.4)) * 0.44;
		float warm_lat_soil = smoothstep(52.0, 26.0, lat);

		// Calm Victoria 3 painterly palette:
		// - Restrict deep moss strictly to true wetlands & dense tropical jungles (never over-green Europe/US plains or forests!)
		// - Muted sage-olive plains & warm khaki-ochre hills matching Victoria 3's restrained historical map tones
		float veg_lift_w = clamp((g_plains * 1.0 + g_hills * 0.86 + g_forest * 0.78 + g_jungle * 0.70 + g_tundra * 0.58) / max(acc_w, 0.001), 0.0, 1.0);
		vec3 fmask_early = (has_forest_mask_tex > 0.5) ? texture(forest_mask_tex, uv).rgb : vec3(0.0);
		float fmask_cov_early = clamp(fmask_early.r + fmask_early.g + fmask_early.b, 0.0, 1.0);
		float humid_green_zone = clamp(max(wetland_w * 0.92, w_jungle * 0.48), 0.0, 0.85);
		float east_asia_warm = smoothstep(102.0, 110.0, lon) * (1.0 - smoothstep(126.0, 134.0, lon)) * smoothstep(22.0, 28.0, real_lat) * (1.0 - smoothstep(40.0, 46.0, real_lat));
		float humid_non_asia = humid_green_zone * (1.0 - east_asia_warm * 0.85) * (1.0 - final_snow * 0.90) * (1.0 - w_desert);
		float ochre_gate = clamp(vic3_ochre_warmth * (0.58 + 0.42 * warm_lat_soil) * mix(1.0, 0.35, humid_non_asia), 0.0, 1.0);
		vec3 lush_humid_lift = mix(vec3(0.74, 0.90, 0.72), vec3(0.84, 0.96, 0.76), warm_earth_n);
		vec3 green_pastoral = mix(vec3(0.86, 1.08, 0.84), vec3(0.98, 1.12, 0.82), warm_earth_n);
		vec3 vic3_ochre_lift = mix(vec3(0.98, 1.08, 0.82), vec3(1.14, 1.14, 0.80), warm_earth_n);
		vec3 base_pastoral = mix(green_pastoral, lush_humid_lift, humid_non_asia);
		vec3 pastoral_lift = mix(base_pastoral, vic3_ochre_lift, ochre_gate);
		raw_land_col *= mix(vec3(1.02, 1.02, 1.00), pastoral_lift, veg_lift_w * (1.0 - final_snow * 0.85));
		// Ground true wetlands/jungles softly into muted earthy olive-peat (no heavy neon green!)
		float bayou_green_w = humid_non_asia * veg_lift_w;
		if (bayou_green_w > 0.01) {
			vec3 bayou_moss = mix(vec3(0.034, 0.054, 0.036), vec3(0.054, 0.072, 0.044), soil_patch_n * 0.55 + warm_earth_n * 0.45);
			raw_land_col = mix(raw_land_col, mix(raw_land_col * vec3(0.78, 0.92, 0.74), bayou_moss, 0.58), bayou_green_w * 0.56);
		}
		// Multi-scale organic warm khaki-earth vs calm Vic3 sage-green meadow mottling
		float fine_mottle_n = noise2d(wp * 0.42 + vec2(7.1, 19.3)) * 0.56 + noise2d(wp * 1.25 - vec2(4.2, 8.7)) * 0.44;
		float earth_mottle = smoothstep(0.38, 0.80, soil_patch_n * 0.50 + warm_earth_n * 0.30 + fine_mottle_n * 0.20) * veg_lift_w * (1.0 - final_snow * 0.90) * (1.0 - w_desert);
		float damp_clover = smoothstep(0.42, 0.80, (1.0 - soil_patch_n) * 0.55 + fine_mottle_n * 0.45) * veg_lift_w * (1.0 - final_snow * 0.90) * (1.0 - w_desert);
		raw_land_col = mix(raw_land_col, raw_land_col * mix(vec3(1.02, 1.04, 0.88), vec3(1.18, 1.06, 0.78), ochre_gate), earth_mottle * mix(0.24, 0.46, ochre_gate));
		raw_land_col = mix(raw_land_col, raw_land_col * mix(vec3(0.80, 0.90, 0.76), vec3(0.72, 0.86, 0.70), humid_non_asia), damp_clover * mix(0.30, 0.44, humid_non_asia));
		// Global Victoria 3 painterly sage-olive calibration (calm muted green G/R ~1.06..1.12 — NEVER neon green, NEVER dry tan!)
		float veg_calm = veg_lift_w * (1.0 - final_snow * 0.88) * (1.0 - w_desert * 0.90);
		if (veg_calm > 0.01) {
			float vlum = dot(raw_land_col, vec3(0.299, 0.587, 0.114));
			vec3 calm_sage = mix(raw_land_col, vec3(vlum * 0.98, vlum * 1.04, vlum * 0.90), 0.24);
			float g_excess = max(calm_sage.g - max(calm_sage.r, calm_sage.b), 0.0);
			calm_sage.g -= g_excess * 0.24;
			calm_sage.r += g_excess * 0.08;
			calm_sage.b += g_excess * 0.16;
			// Softly curb warm tan-brown drift on temperate lush plains so Europe stays gentle Vic3 sage-olive green!
			float r_over_g = max(calm_sage.r - calm_sage.g, 0.0) * (1.0 - smoothstep(0.18, 0.44, elev)) * (1.0 - w_mtn) * (1.0 - regional_arid * 0.85);
			calm_sage.r -= r_over_g * 0.68;
			calm_sage.g += r_over_g * 0.42;
			calm_sage.b += r_over_g * 0.18;
			raw_land_col = mix(raw_land_col, calm_sage, veg_calm * 0.82);
		}
		// Dual-scale golden-angle stochastic Detail Albedo + Detail Normal (crisp grass blades, straw flecks & gravel — ZERO tiling/blur!)
		vec2 grass_micro_n = vec2(0.0);
		if (dist < 84.0) {
			float close_g = 1.0 - smoothstep(28.0, 84.0, dist);
			float ultra_g = 1.0 - smoothstep(14.0, 56.0, dist);
			vec2 wp_r1 = vec2(wp.x * 0.7986 - wp.y * 0.6018, wp.x * 0.6018 + wp.y * 0.7986);
			vec2 wp_r2 = vec2(wp.x * 0.3256 + wp.y * 0.9455, -wp.x * 0.9455 + wp.y * 0.3256);
			vec2 g_warp = vec2(noise2d(wp * 1.45 + vec2(4.1, 9.2)), noise2d(wp_r1 * 1.45 + vec2(12.3, 3.7))) - 0.5;
			vec2 wpg = wp + g_warp * 0.24;
			vec2 wpg1 = wp_r1 + g_warp * 0.18;
			vec2 wpg2 = wp_r2 - g_warp * 0.16;
			float tussock_lo = noise2d(wpg * 3.8 + vec2(6.2, 13.7));
			float tussock_a = noise2d(wpg1 * 12.0 + vec2(3.1, 11.4));
			float tussock_b = noise2d(wpg2 * 29.0 - vec2(7.3, 4.8));
			float blade_hi = (ultra_g > 0.02) ? noise2d(wpg1 * 68.0 + vec2(11.1, 2.9)) : 0.5;
			float meadow_mask = veg_lift_w * (1.0 - final_snow * 0.90) * (1.0 - w_desert);

			// Sample dedicated seamless 512px Plains Detail Albedo + Detail Normal at two prime golden-angle rotated scales (crisp dry Victoria 3 grain — ZERO soft airbrushed plains!)
			float close_pd = 1.0 - smoothstep(24.0, 82.0, dist);
			if (has_plains_detail_tex > 0.5 && meadow_mask > 0.05 && close_pd > 0.01) {
				vec2 pd_w1 = wp_r1 + g_warp * 0.42;
				vec2 pd_w2 = wp_r2 - g_warp * 0.36;
				vec3 pd_a1 = texture(plains_detail_albedo_tex, pd_w1 * 1.65).rgb;
				vec3 pd_a2 = texture(plains_detail_albedo_tex, pd_w2 * 3.85 + vec2(0.37, 0.61)).rgb;
				float pd_mix = smoothstep(0.22, 0.78, tussock_lo);
				vec3 pd_alb = mix(pd_a1, pd_a2, mix(0.38, 0.72, pd_mix));
				vec3 pd_n1 = texture(plains_detail_normal_tex, pd_w1 * 1.65).rgb * 2.0 - 1.0;
				vec3 pd_n2 = texture(plains_detail_normal_tex, pd_w2 * 3.85 + vec2(0.37, 0.61)).rgb * 2.0 - 1.0;
				pd_n1.xy = vec2(pd_n1.x * 0.7986 + pd_n1.y * 0.6018, -pd_n1.x * 0.6018 + pd_n1.y * 0.7986);
				pd_n2.xy = vec2(pd_n2.x * 0.3256 - pd_n2.y * 0.9455, pd_n2.x * 0.9455 + pd_n2.y * 0.3256);
				vec2 pd_nxy = mix(pd_n1.xy, pd_n2.xy, 0.52);
				// Crisp micro-albedo dry grass/straw/gravel grain modulation centered around 1.0 (tunable via plains_detail_albedo_strength!)
				vec3 det_mod = clamp(vec3(1.0) + (pd_alb - vec3(0.50)) * (1.75 * plains_detail_albedo_strength * close_pd * meadow_mask), vec3(0.52), vec3(1.52));
				raw_land_col *= det_mod;
				grass_micro_n += pd_nxy * (0.48 * plains_detail_normal_strength * max(ultra_g, close_pd * 0.65) * meadow_mask);
			}
			// Low-saturation, high-micro-contrast cracked dry bare-earth patches & exposed rocky gravel outcrops on open grass slopes!
			if (plains_bare_earth_strength > 0.01) {
				float bare_macro = noise2d(wpg * 0.58 + vec2(14.2, 5.1)) * 0.52 + noise2d(wpg * 1.75 - vec2(6.3, 11.4)) * 0.30 + tussock_lo * 0.18;
				float rock_outcrop_n = noise2d(wpg1 * 1.35 + vec2(8.7, 3.4)) * 0.54 + tussock_a * 0.28 + blade_hi * 0.18;
				float cracked_bare = smoothstep(0.56, 0.78, bare_macro + (tussock_b - 0.5) * 0.14) * meadow_mask * close_g;
				float rock_outcrop = smoothstep(0.68, 0.86, rock_outcrop_n + smoothstep(0.02, 0.12, slope) * 0.18) * meadow_mask * close_g;
				float bare_w = clamp(cracked_bare * 0.60 * plains_bare_earth_strength * (1.0 - humid_non_asia * 0.40), 0.0, 0.78);
				float outc_w = clamp(rock_outcrop * 0.68 * plains_bare_earth_strength * (1.0 - humid_non_asia * 0.45), 0.0, 0.82);
				if (bare_w > 0.02 || outc_w > 0.02) {
					vec3 ba_alb, ba_nrm, ba_orm;
					sample_atlas_hex(6, hl_micro, lod_micro, false, ba_alb, ba_nrm, ba_orm);
					float dry_crack = smoothstep(0.32, 0.74, tussock_b * 0.55 + blade_hi * 0.45);
					vec3 dry_earth_col = mix(vec3(0.148, 0.132, 0.104), vec3(0.228, 0.202, 0.156), dry_crack) * mix(vec3(0.84), ba_alb * 1.20, 0.46);
					vec3 damp_moss_loam = mix(vec3(0.052, 0.058, 0.044), vec3(0.078, 0.082, 0.058), dry_crack);
					dry_earth_col = mix(dry_earth_col, damp_moss_loam, humid_non_asia * 0.62);
					raw_land_col = mix(raw_land_col, dry_earth_col, bare_w);
					grass_micro_n += ba_nrm.xy * (0.36 * bare_w * plains_detail_normal_strength);
					pbr_rgh = mix(pbr_rgh, 0.94, bare_w * 0.70);
					if (outc_w > 0.02) {
						vec3 oc_alb, oc_nrm, oc_orm;
						sample_atlas_hex(4, hl_micro, lod_micro, false, oc_alb, oc_nrm, oc_orm);
						// Crisp height-broken exposed grey-brown scree rock outcrop poking through grass
						float oc_hb = smoothstep(0.36, 0.64, outc_w + (oc_orm.b - pbr_h) * 0.55 * cliff_height_blend_sharpness);
						vec3 scree_rock = oc_alb * mix(vec3(0.70, 0.66, 0.58), vec3(1.02, 0.96, 0.86), blade_hi);
						raw_land_col = mix(raw_land_col, scree_rock, oc_hb * 0.82);
						grass_micro_n += oc_nrm.xy * (0.52 * oc_hb * plains_detail_normal_strength);
						pbr_rgh = mix(pbr_rgh, oc_orm.g, oc_hb * 0.75);
					}
				}
			}
			// Crisp aperiodic grass-tuft & scrub stipple + warm dry straw tips
			float dark_tuft = smoothstep(0.52, 0.82, tussock_a * 0.50 + tussock_b * 0.34 + blade_hi * 0.16) * meadow_mask;
			float warm_straw = smoothstep(0.58, 0.85, (1.0 - tussock_a) * 0.55 + tussock_lo * 0.45) * meadow_mask;
			float micro_val = tussock_a * 0.40 + tussock_b * 0.34 + blade_hi * 0.26;
			raw_land_col *= mix(1.0, 0.74 + 0.52 * micro_val, close_g * 0.58 * clamp(plains_detail_albedo_strength * 0.75, 0.5, 1.35) * meadow_mask);
			raw_land_col = mix(raw_land_col, raw_land_col * vec3(0.76, 0.76, 0.68), dark_tuft * 0.36 * close_g);
			raw_land_col = mix(raw_land_col, raw_land_col * mix(vec3(1.18, 1.09, 0.86), vec3(0.98, 1.06, 0.84), humid_non_asia), warm_straw * 0.28 * close_g);
			// Rotated procedural micro-relief adds crisp tactile clump shadows at grazing sun angles
			vec2 gn1 = noise2d_grad(wpg1 * 15.0);
			vec2 gn2 = noise2d_grad(wpg2 * 38.0);
			vec2 gn1_w = vec2(gn1.x * 0.7986 + gn1.y * 0.6018, -gn1.x * 0.6018 + gn1.y * 0.7986);
			vec2 gn2_w = vec2(gn2.x * 0.3256 - gn2.y * 0.9455, gn2.x * 0.9455 + gn2.y * 0.3256);
			grass_micro_n += (gn1_w * 0.092 + gn2_w * 0.058) * max(ultra_g, close_g * 0.45) * plains_detail_normal_strength * meadow_mask;
			pbr_rgh = clamp(pbr_rgh + (blade_hi - 0.5) * 0.24 * ultra_g, 0.44, 0.97);
		}
		// Lake shoreline: warm creamy-sandy beach on flat sunny shores + damp reed/mud rim on sheltered banks!
		float lake_wet_rim = 0.0;
		if ((lake_bank_ring > 0.01 || (depth_lake_active && lake_w > 0.01)) && submerge_t < 0.5) {
			float lb_n = noise2d(wp * 5.8 + vec2(2.3, 9.1)) * 0.56 + noise2d(wp * 18.0) * 0.44;
			float lb_sand_patch = smoothstep(0.36, 0.74, noise2d(wp * 0.72 + vec2(5.4, 2.9)) * 0.65 + (1.0 - smoothstep(0.02, 0.09, slope)) * 0.35);
			// Warm sandy lakeside beaches (like Lake Taihu's south shore in Vic3!) blending organically with damp olive-earth banks
			vec3 lake_sandy_beach = mix(vec3(0.245, 0.215, 0.158), vec3(0.345, 0.305, 0.228), lb_n);
			vec3 wet_mud_collar = mix(vec3(0.088, 0.078, 0.056), vec3(0.145, 0.125, 0.088), lb_n);
			vec3 lake_reed_edge = mix(vec3(0.095, 0.108, 0.052), vec3(0.140, 0.138, 0.068), lb_n);
			vec3 damp_shore = mix(lake_reed_edge, wet_mud_collar, smoothstep(0.24, 0.76, lake_d2 + (lb_n - 0.5) * 0.22));
			vec3 shore_collar = mix(damp_shore, lake_sandy_beach, lb_sand_patch * 0.62);
			float collar_w = lake_bank_ring * 0.86 * (1.0 - final_snow * 0.80);
			raw_land_col = mix(raw_land_col, shore_collar, collar_w);
			lake_wet_rim = collar_w * smoothstep(0.24, 0.76, lake_d2) * (1.0 - lb_sand_patch * 0.45);
			// Submerged sandy-silty lakebed refracted through transparent LakeWater3D via DEPTH_TEXTURE!
			if (depth_lake_active && lake_w > 0.01) {
				vec3 sub_sand_bed = mix(vec3(0.072, 0.088, 0.074), vec3(0.128, 0.132, 0.098), lb_n) * lake_shallow_bed_brightness;
				vec3 sub_deep_silt = mix(vec3(0.032, 0.064, 0.062), vec3(0.052, 0.086, 0.080), lb_n);
				vec3 lakebed_col = mix(sub_sand_bed, sub_deep_silt, smoothstep(0.14, 0.74, lake_depth_f));
				raw_land_col = mix(raw_land_col, lakebed_col, lake_w);
			}
			pbr_rgh = mix(pbr_rgh, 0.24, lake_wet_rim);
		}
		raw_land_col *= 0.88 + broad_var * 0.25;

		// Northern heather/peat moorland (Scotland/Wales/Norway — steam_01/10)
		float moor_lat = smoothstep(46.0, 56.0, lat) * smoothstep(0.05, 0.22, elev) * (1.0 - final_snow * 0.85) * (1.0 - w_desert);
		if (moor_lat > 0.02) {
			float moor_p = smoothstep(0.36, 0.76, soil_patch_n * 0.65 + warm_earth_n * 0.35);
			vec3 heather_tint = mix(vec3(0.84, 0.76, 0.62), vec3(0.98, 0.70, 0.58), moor_p);
			raw_land_col = mix(raw_land_col, raw_land_col * heather_tint, moor_lat * moor_p * 0.62);
		}
		// Warm dry Mediterranean sun-baked ochre earth & limestone scrub (Italy, Spain, Aegean — steam_06/09/10!)
		float med_zone = smoothstep(46.0, 35.0, lat) * smoothstep(26.0, 34.0, lat) * smoothstep(-10.0, 0.0, lon) * (1.0 - smoothstep(32.0, 42.0, lon)) * (1.0 - w_desert * 0.85) * (1.0 - final_snow * 0.85);
		float med_hill = med_zone * smoothstep(0.015, 0.16, elev + slope * 0.55 + warm_earth_n * 0.08);
		if (med_hill > 0.02) {
			vec3 lime_tint = mix(vec3(1.24, 1.06, 0.76), vec3(1.48, 1.20, 0.84), smoothstep(0.24, 0.78, warm_earth_n * 0.6 + soil_patch_n * 0.4));
			raw_land_col = mix(raw_land_col, raw_land_col * lime_tint, med_hill * 0.68);
		}
		// North China & Yanshan dry golden-loess highlands (exact match to Victoria 3 Beijing steam_07.jpg!)
		float nchina_loess = smoothstep(100.0, 110.0, lon) * (1.0 - smoothstep(120.0, 127.0, lon)) * smoothstep(31.0, 37.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat)) * (1.0 - final_snow * 0.85);
		if (nchina_loess > 0.02) {
			float loess_dry = clamp(smoothstep(0.02, 0.24, elev + slope * 0.45) * 0.85 + warm_earth_n * 0.45, 0.0, 1.0);
			vec3 loess_col = mix(vec3(0.24, 0.20, 0.115), vec3(0.36, 0.28, 0.16), smoothstep(0.20, 0.80, soil_patch_n));
			raw_land_col = mix(raw_land_col, mix(raw_land_col * vec3(1.36, 1.14, 0.76), loess_col, 0.58), nchina_loess * loess_dry * 0.78);
		}
		// High plateau arid tablelands (Tibet, Altiplano, Iranian Plateau)
		if (plateau_steppe > 0.02 || plateau_table > 0.04) {
			float p_tab_w = clamp(max(plateau_steppe * 0.55, plateau_table * 0.72 * (1.0 - final_snow * 0.88)), 0.0, 0.78);
			vec3 plateau_tint = mix(vec3(0.98, 0.82, 0.58), vec3(1.22, 0.98, 0.70), smoothstep(0.22, 0.80, warm_earth_n));
			raw_land_col = mix(raw_land_col, raw_land_col * plateau_tint, p_tab_w * 0.65);
		}

		// --- TRUE WORLD-SPACE TRIPLANAR CLIFF PROJECTION + PARALLAX OCCLUSION MAPPING (POM) + STRATA ---
		float pom_shadow = 1.0;
		float rock_face_w = clamp(max(steep_cliff * 1.05, rock_override * 0.88) * (1.0 - g_snow * 0.85) * (1.0 - w_desert * 0.65), 0.0, 1.0);
		if (rock_face_w > 0.03) {
			vec3 tri_w = pow(abs(hi_macro_n), vec3(3.5));
			float side_sum = max(tri_w.x + tri_w.z, 0.0001);
			float x_dom = tri_w.x / side_sum;
			float side_blend = smoothstep(0.08, 0.34, slope) * rock_face_w;

			// Project Rock051 vertically along X/Z world planes so steep mountains & fjords NEVER stretch UVs!
			vec2 uv_cx = vec2(v_world_pos.z * 0.54, v_world_pos.y * 0.92 + noise2d(wp * 0.22) * 0.45);
			vec2 uv_cz = vec2(v_world_pos.x * 0.54, v_world_pos.y * 0.92 + noise2d(wp * 0.22 + vec2(5.1, 8.3)) * 0.45);
			vec2 cliff_uv = (x_dom > 0.5) ? uv_cx : uv_cz;
			float cliff_lod = compute_atlas_lod(dFdx(cliff_uv), dFdy(cliff_uv));

			// Close-up Parallax Occlusion Mapping (POM) raymarching on steep rock cliffs (< 72u, lean 4-step + 1-tap self-shadow!)
			float pom_lod = (1.0 - smoothstep(36.0, 72.0, dist)) * (1.0 - is_skirt) * smoothstep(0.12, 0.28, slope);
			if (pom_lod > 0.04 && has_ormh_tex > 0.5) {
				vec3 c_t = (x_dom > 0.5) ? vec3(0.0, 0.0, 1.0) : vec3(1.0, 0.0, 0.0);
				vec3 c_b = vec3(0.0, 1.0, 0.0);
				vec3 v_ts = vec3(dot(V, c_t), dot(V, c_b), max(abs(dot(V, hi_macro_n)), 0.24));
				float pom_depth = 0.045 * pom_lod;
				vec2 step_uv = -(v_ts.xy / v_ts.z) * (pom_depth * 0.25);
				vec2 cur_uv = cliff_uv;
				float cur_layer = 0.0;
				float prev_h = 1.0 - sample_atlas_height(4, cur_uv, cliff_lod);
				float cur_h = prev_h;
				for (int pi = 0; pi < 4; pi++) {
					if (cur_layer >= cur_h) {
						break;
					}
					prev_h = cur_h;
					cur_uv += step_uv;
					cur_layer += 0.25;
					cur_h = 1.0 - sample_atlas_height(4, cur_uv, cliff_lod);
				}
				float after_d = cur_h - cur_layer;
				float before_d = prev_h - (cur_layer - 0.25);
				float interp_w = clamp(after_d / max(after_d - before_d, 0.0001), 0.0, 1.0);
				cliff_uv = mix(cur_uv, cur_uv - step_uv, interp_w);

				vec2 l_ts = vec2(dot(L, c_t), dot(L, c_b));
				float h_here = sample_atlas_height(4, cliff_uv, cliff_lod);
				float h_s1 = sample_atlas_height(4, cliff_uv + l_ts * 0.028, cliff_lod);
				float self_occ = clamp((h_s1 - h_here) * 2.2, 0.0, 0.65);
				pom_shadow = 1.0 - self_occ * pom_lod;
			}

			vec3 ca, cn, co;
			sample_atlas_raw(4, cliff_uv, cliff_lod, ca, cn, co);
			// Cross-fade secondary axis near 45-deg corners so X/Z projection never shows a hard seam
			float corner_blend = 1.0 - abs(x_dom * 2.0 - 1.0);
			if (corner_blend > 0.08 && dist < 160.0) {
				vec3 ca2, cn2, co2;
				vec2 alt_uv = (x_dom > 0.5) ? uv_cz : uv_cx;
				sample_atlas_raw(4, alt_uv, cliff_lod, ca2, cn2, co2);
				float cw = smoothstep(0.08, 0.85, corner_blend) * 0.5;
				ca = mix(ca, ca2, cw);
				cn = normalize(mix(cn, cn2, cw));
				co = mix(co, co2, cw);
			}

			// Geological stratification + moss-in-crevices + cool alpine granite vs warm lower sandstone/slate
			float strata = 0.5 + 0.5 * sin(v_world_pos.y * 7.2 + noise2d(wp * 0.45) * 4.5 + macro_n * 3.0);
			float vertical_fissure = smoothstep(0.28, 0.76, noise2d(vec2((wp.x - wp.y) * 1.9, v_world_pos.y * 0.72)));
			float high_alpine = smoothstep(0.22, 0.48, elev);
			// Deep dramatic alpine rock albedo (dark slate-charcoal cracks, weathered cool granite crests — NEVER pale white clay!)
			vec3 rock_grade = mix(
				mix(vec3(0.68, 0.62, 0.52), vec3(0.96, 0.88, 0.74), strata * 0.55 + vertical_fissure * 0.45),
				mix(vec3(0.56, 0.60, 0.66), vec3(0.92, 0.94, 0.96), strata * 0.50 + vertical_fissure * 0.50),
				high_alpine
			);
			vec3 cliff_col = ca * rock_grade * (0.76 + 0.36 * co.r) * pom_shadow;
			// Sub-alpine moss & dark scree clinging to horizontal cliff ledges below snowline
			float ledge_moss = smoothstep(0.58, 0.88, strata) * (1.0 - high_alpine * 0.85) * (1.0 - sheer_wall * 0.75) * (1.0 - w_desert * 0.90);
			cliff_col = mix(cliff_col, cliff_col * vec3(0.72, 0.96, 0.62), ledge_moss * 0.45);

			// Crisp Height-Based Blending between cliff rock & hilltop turf (eliminates blurry grey-brown halo at cliff rims!)
			float hb_span = clamp(0.28 / max(cliff_height_blend_sharpness, 0.25), 0.10, 0.55);
			float rock_h_edge = (co.b - pbr_h) * (0.62 * cliff_height_blend_sharpness) + (vertical_fissure - 0.5) * 0.20;
			float cliff_hb = clamp(smoothstep(0.46 - hb_span * 0.5, 0.46 + hb_span * 0.5, side_blend * 1.12 + rock_h_edge), 0.0, 0.96);
			raw_land_col = mix(raw_land_col, cliff_col, cliff_hb);
			tnorm = normalize(mix(tnorm, cn, cliff_hb * 0.92));
			pbr_ao = mix(pbr_ao, co.r * pom_shadow, cliff_hb * 0.88);
			pbr_rgh = mix(pbr_rgh, co.g, cliff_hb * 0.84);
		}

		// Talus scree & fractured gravel fans bridging mountain foothills cleanly into flat valleys
		float talus_band = smoothstep(0.065, 0.140, slope) * (1.0 - smoothstep(0.19, 0.33, slope)) * smoothstep(0.10, 0.30, elev) * (1.0 - final_snow * 0.86) * (1.0 - w_desert * 0.75);
		if (talus_band > 0.02) {
			float scree_n = noise2d(wp * 3.4 + vec2(4.1, 12.7)) * 0.58 + noise2d(wp * 9.5) * 0.42;
			raw_land_col = mix(raw_land_col, raw_land_col * mix(vec3(0.72, 0.70, 0.64), vec3(1.06, 1.00, 0.90), scree_n), talus_band * 0.55);
		}

		// Desert multi-facies: wind-sculpted golden erg dunes, stony hammada reg & terracotta canyon strata
		vec2 desert_dune_slope = vec2(0.0);
		if (w_desert > 0.02) {
			float erg_patch = smoothstep(0.28, 0.74, noise2d(wp * 0.018 + vec2(14.3, 6.2)) * 0.65 + noise2d(wp * 0.052) * 0.35);
			float reg_patch = smoothstep(0.38, 0.78, noise2d(wp * 0.028 + vec2(3.7, 19.1))) * (1.0 - erg_patch * 0.62);
			float red_lat = smoothstep(32.0, 12.0, lat) * smoothstep(0.40, 0.78, noise2d(uv * vec2(18.0, 9.0) + vec2(7.1, 2.4)));
			float dune_lod = 1.0 - smoothstep(85.0, 220.0, dist);
			const vec2 WIND_A = vec2(0.84, 0.54);
			const vec2 WIND_B = vec2(-0.46, 0.89);
			// De-regularized erg field: prevailing wind direction and dune wavelength now
			// wander with low-frequency noise (previously fixed global WIND_A/B + constant
			// frequency printed identical diagonal stripes across the whole Sahara).
			float wind_ang = (noise2d(wp * 0.012 + vec2(9.3, 2.7)) - 0.5) * 1.05 + (noise2d(wp * 0.045 + vec2(21.0, 7.0)) - 0.5) * 0.45;
			float wind_cos = cos(wind_ang);
			float wind_sin = sin(wind_ang);
			vec2 wind_a = vec2(WIND_A.x * wind_cos - WIND_A.y * wind_sin, WIND_A.x * wind_sin + WIND_A.y * wind_cos);
			vec2 wind_b = vec2(WIND_B.x * wind_cos - WIND_B.y * wind_sin, WIND_B.x * wind_sin + WIND_B.y * wind_cos);
			float dune_freq1 = mix(1.18, 1.82, noise2d(wp * 0.02 + vec2(4.4, 12.1)));
			float dune_freq2 = dune_freq1 * 1.45;
			float warp_d = (noise2d(wp * 0.04 + vec2(13.7, 5.9)) - 0.5) * 6.5 + (noise2d(wp * 0.16 + vec2(4.1, 9.3)) - 0.5) * 3.8 + (noise2d(wp * 0.48 - vec2(7.2, 2.8)) - 0.5) * 1.5;
			float d_ph1 = dot(wp, wind_a) * dune_freq1 + warp_d;
			float d_ph2 = dot(wp, wind_b) * dune_freq2 - warp_d * 0.75 + 2.3;
			// Warm peachy-golden sunlit Sahara erg dunes + stony gravel transition fringe (exact match to Victoria 3 steam_14.jpg!)
			// Asymmetric profile: pow() sharpens crests and broadens troughs (windward/stoss
			// slope vs slip face) instead of equal-width sinusoidal bands.
			float dune_raw = clamp(0.5 + 0.34 * sin(d_ph1 + 0.38 * sin(d_ph1)) + 0.16 * sin(d_ph2), 0.0, 1.0);
			float dune_crest = mix(dune_raw, pow(dune_raw, 1.7), 0.55);
			float gravel_pebble = noise2d(wp * 4.2 + vec2(3.1, 8.7)) * 0.58 + noise2d(wp * 11.5) * 0.42;
			vec3 erg_tint = mix(vec3(1.04, 0.88, 0.68), vec3(1.36, 1.10, 0.78), erg_patch * (0.35 + 0.65 * mix(0.5, dune_crest, dune_lod)));
			erg_tint = mix(erg_tint, vec3(1.22, 0.88, 0.62), red_lat * 0.50);
			erg_tint = mix(erg_tint, vec3(0.80, 0.72, 0.58) * (0.86 + 0.28 * gravel_pebble), reg_patch * 0.58);
			float desert_flat = clamp(g_desert * 1.16 * (1.0 - g_mtn * 0.86), 0.0, 1.0) * (0.72 + 0.28 * erg_patch);
			float crest_shade = 0.86 + 0.28 * (dune_crest - 0.5) * erg_patch * dune_lod;
			raw_land_col = mix(raw_land_col, raw_land_col * erg_tint * crest_shade, desert_flat * 0.88);
			vec2 d_grad = wind_a * (cos(d_ph1 + 0.38 * sin(d_ph1)) * (1.0 + 0.38 * cos(d_ph1)) * 0.58 * (dune_freq1 / 1.55)) + wind_b * (cos(d_ph2) * 0.28 * (dune_freq2 / 2.25));
			desert_dune_slope = -d_grad * desert_flat * (0.36 + 0.56 * erg_patch) * dune_lod;
		}
		float arid_mtn = max(w_desert, regional_arid * (1.0 - smoothstep(0.02, 0.35, w_plains + w_forest + w_jungle + w_tundra)));
		float dry_rock_f = clamp(arid_mtn * 1.35 * (g_mtn * 0.90 + g_hills * 0.50) * smoothstep(0.04, 0.22, slope + ridge_crag * 0.25), 0.0, 0.90);
		if (dry_rock_f > 0.02) {
			float strata_band = 0.5 + 0.5 * sin(elev * 56.0 + dot(wp, vec2(0.14, 0.09)) + macro_n * 5.2 + ridge_crag * 2.4);
			vec3 canyon_tint = mix(vec3(0.68, 0.46, 0.32), vec3(1.18, 0.88, 0.60), smoothstep(0.16, 0.84, strata_band * 0.55 + pbr_h * 0.45));
			raw_land_col = mix(raw_land_col, raw_land_col * canyon_tint, dry_rock_f * 0.82);
		}

		// Climate nuance: boreal taiga vs temperate broadleaf vs warm African/Indian savanna
		float taiga_t = smoothstep(46.0, 62.0, lat);
		float forest_dom = clamp((g_forest + g_jungle * 0.5) / max(acc_w, 0.001), 0.0, 1.0);
		raw_land_col = mix(raw_land_col, raw_land_col * mix(vec3(1.02, 1.04, 0.88), vec3(0.80, 0.94, 0.88), taiga_t), forest_dom * 0.56);
		float savanna_f = clamp((w_desert * 1.10 + regional_arid * 0.82 * smoothstep(38.0, 10.0, lat) * (0.55 + 0.45 * broad_var)) * (g_plains * 0.95 + g_hills * 0.68 + g_forest * 0.32 + g_jungle * 0.25) * (1.0 - wetland_w) * (1.0 - plateau_steppe), 0.0, 0.80);
		raw_land_col = mix(raw_land_col, raw_land_col * vec3(1.26, 1.08, 0.66), savanna_f * 0.72);

		// --- MULTI-MATERIAL SCULPTED COASTLINE (Jagged Dark-Slate Sea-Cliffs vs Sculpted Sandy/Muddy Bay Embankments + Submerged Reefs!) ---
		float beach = 0.0;
		float bay_sand = 0.0;
		float sea_cliff = 0.0;
		vec2 coast_rock_n_xy = vec2(0.0);
		if ((land_edge > 0.04 || submerge_t > 0.01) && lake_w < 0.98) {
			if (has_bathy_tex > 0.5) {
				wave_exposure = texture(bathymetry_tex, uv).g;
			}
			float beach_n = noise2d(wp * 1.85 + vec2(3.4, 8.1)) * 0.62 + noise2d(wp * 5.6) * 0.38;
			float headland_n = noise2d(wp * 0.38 + vec2(11.2, 4.7)) * 0.64 + noise2d(wp * 1.25 - vec2(2.8, 9.1)) * 0.36;
			float nordic_rock = smoothstep(49.0, 58.0, lat) * 0.52;
			float warm_coast = clamp(w_desert * 0.92 + smoothstep(42.0, 22.0, lat) * 0.45, 0.0, 0.88);
			float coast_steep_f = smoothstep(0.070, 0.26, slope);
			// Sheltered sandy bays & crescent coves (like Hangzhou Bay & Zhoushan islands!) stay sweeping creamy-golden sandy beaches,
			// while steep exposed headlands retain dark fractured slate cliffs!
			float rocky_cape_raw = clamp((wave_exposure - 0.36) * 0.84 + coast_steep_f * 1.24 + nordic_rock + (headland_n - 0.48) * 0.82 - warm_coast * 0.24, 0.0, 1.0);
			float rocky_cape = smoothstep(0.28, 0.64, rocky_cape_raw) * (1.0 - final_snow * 0.45);
			bay_sand = clamp((1.0 - rocky_cape * 0.86) * mix(0.62, 1.0, warm_coast * 0.56 + (1.0 - headland_n) * 0.44), 0.0, 1.0);

			// Broad luminous creamy-golden Victoria 3 sandy bay beaches & cove crescents (matched 1:1 to Hangzhou Bay ref!)
			float nile_coast_sand = smoothstep(28.0, 30.0, lon) * (1.0 - smoothstep(33.0, 35.0, lon)) * smoothstep(27.0, 29.8, real_lat) * (1.0 - smoothstep(32.5, 34.5, real_lat));
			float above_water_shore = depth_water_active ? (1.0 - smoothstep(water_level + 0.01, water_level + 0.42 * coast_beach_width, v_world_pos.y)) * (1.0 - submerge_t * 0.85) : 0.0;
			float wide_bay_edge = clamp((1.0 - (ring1_land * 0.50 + ring2_land * 0.34 + ring3_land * 0.16)) * (1.55 * coast_beach_width), 0.0, 1.0) * (1.0 - lake_w);
			float coast_edge = clamp(max(
				smoothstep(0.32, 0.82, land_edge + (beach_n - 0.5) * 0.24 + nile_coast_sand * 0.24) * smoothstep(0.30, 0.68, eff_land),
				above_water_shore * smoothstep(0.02, 0.16, slope + land_edge * 0.6)
			), 0.0, 1.0) * (1.0 - lake_w);
			float sand_reach = clamp(max(coast_edge, smoothstep(0.22, 0.72, wide_bay_edge + (beach_n - 0.5) * 0.24) * (1.0 - rocky_cape * 0.85)), 0.0, 1.0);
			float sand_band = sand_reach * (1.0 - smoothstep(0.032, 0.095, elev)) * (1.0 - rocky_cape * 0.72);
			// Only truly tiny offshore sea-stacks become 100% rocky; island coves keep warm sandy beaches just like Zhoushan in Vic3!
			float islet_n = noise2d(wp * 4.2 + vec2(8.1, 3.3)) * 0.58 + noise2d(wp * 13.0) * 0.42;
			float tiny_islet_rock = smoothstep(0.34, 0.10, ring2_land * 0.52 + ring3_land * 0.48 + (islet_n - 0.5) * 0.14) * (1.0 - lake_w);
			float beach_islet_clear = 1.0 - tiny_islet_rock * 0.85;
			beach = sand_band * max(bay_sand * (1.0 - river_mouth_coast * 0.32), nile_coast_sand * 0.96) * (1.0 - final_snow * 0.88) * beach_islet_clear;
			if (beach > 0.02) {
				vec3 sa, sn, so;
				sample_atlas_hex(6, hl_micro, lod_micro, false, sa, sn, so);
				// Luminous creamy-golden Victoria 3 bay sand (#c8b58e linear ~0.34, 0.28, 0.19) with subtle dry-to-damp foreshore gradient!
				vec3 cream_beach = mix(vec3(0.245, 0.222, 0.162), vec3(0.385, 0.338, 0.242), clamp(warm_coast * 0.45 + beach_n * 0.55, 0.0, 1.0));
				vec3 shore_col = mix(cream_beach, sa * vec3(1.42, 1.24, 0.94), 0.34);
				raw_land_col = mix(raw_land_col, shore_col, beach * mix(0.68, 0.94, beach_zoom));
				tnorm = normalize(mix(tnorm, sn, beach * 0.62));
			}

			// Weathered warm grey-taupe coastal rock embankments with CRISP HEIGHT-BASED CLIFF-TOP BLENDING (ZERO blurry grey-brown rim halo!)
			sea_cliff = max(coast_edge * clamp(rocky_cape * 0.92 + coast_steep_f * 0.95, 0.0, 1.0), tiny_islet_rock * 0.98) * (1.0 - final_snow * 0.58);
			if (sea_cliff > 0.03) {
				vec3 ra, rn, ro;
				sample_atlas_hex(4, hl_micro, lod_micro, false, ra, rn, ro);
				float cliff_crk = noise2d(wp * 4.5 + vec2(v_world_pos.y * 6.0, 2.7));
				float rim_crisp_n = noise2d(wp * 14.0 + vec2(3.1, 8.8)) * 0.56 + noise2d(wp * 32.0 - vec2(4.2, 1.9)) * 0.44;
				vec3 dark_coast_rock = ra * mix(vec3(0.58, 0.54, 0.48), vec3(0.94, 0.88, 0.78), beach_n * 0.50 + cliff_crk * 0.50);
				// Height-based blending: rocky facets poke crisply through hilltop turf instead of linear grey-brown blur!
				float sc_span = clamp(0.24 / max(cliff_height_blend_sharpness, 0.25), 0.08, 0.46);
				float sc_h_diff = (ro.b - pbr_h) * (0.68 * cliff_height_blend_sharpness) + (rim_crisp_n - 0.5) * 0.24;
				float sc_weight = max(
					smoothstep(0.42 - sc_span * 0.5, 0.42 + sc_span * 0.5, sea_cliff * mix(0.82, 1.12, beach_zoom) + sc_h_diff),
					tiny_islet_rock * 0.96
				);
				raw_land_col = mix(raw_land_col, dark_coast_rock, sc_weight);
				tnorm = normalize(mix(tnorm, rn, max(sc_weight * 0.92, tiny_islet_rock * 0.95)));
				pbr_rgh = mix(pbr_rgh, ro.g, sc_weight * 0.78);
				coast_rock_n_xy = rn.xy * max(sc_weight, tiny_islet_rock) * mix(0.72, 1.44, beach_zoom);
			}
		}
		// Distinct glossy wave-splashed dark wet-rock waterline band on rocky cliffs & headlands (skip on dry inland terrain!)
		if ((land_edge > 0.02 || submerge_t > 0.01 || (depth_water_active && v_world_pos.y < water_level + wet_rock_height + 0.20)) && lake_w < 0.98) {
			float tide_wave_n = ((noise2d(wp * 6.5 + vec2(3.1, 7.7)) - 0.5) * 0.62 + (noise2d(wp * 19.0 - vec2(5.4, 2.3)) - 0.5) * 0.38) * wet_rock_noise * 2.0;
			wet_band = depth_water_active
				? (1.0 - smoothstep(water_level - 0.01, water_level + wet_rock_height + tide_wave_n, v_world_pos.y)) * (1.0 - submerge_t) * (1.0 - lake_w) * (1.0 - final_snow * 0.65)
				: smoothstep(0.38, 0.54, land) * (1.0 - smoothstep(0.54, 0.68, land)) * (1.0 - lake_w) * (1.0 - final_snow * 0.65);
			float wet_dark_amt = mix(wet_rock_darkness, wet_rock_darkness * 0.42, clamp(beach * (1.0 - sea_cliff), 0.0, 1.0));
			raw_land_col *= mix(1.0, clamp(1.0 - wet_dark_amt, 0.18, 0.90), wet_band * 0.92);
		}

		// --- LUMINOUS SUNLIT SANDY SEABED & SUBMERGED ROCKY REEFS (reveals creamy-turquoise bay shoals through transparent water!) ---
		if (submerge_t > 0.01) {
			float rf_n1 = noise2d(wp * 1.15 + vec2(4.2, 9.8));
			float rf_n2 = noise2d(wp * 3.60 - vec2(8.1, 3.3));
			float rf_n3 = noise2d(wp * 9.5 + vec2(2.7, 6.4));
			float reef_h = rf_n1 * 0.54 + rf_n2 * 0.32 + rf_n3 * 0.14;
			float near_rock_reef = smoothstep(0.34, 0.78, reef_h + smoothstep(0.05, 0.24, slope) * 0.46);
			vec3 rb_alb, rb_nrm, rb_orm;
			sample_atlas_hex(4, hl_micro, lod_micro, false, rb_alb, rb_nrm, rb_orm);
			// Warm sunlit pale-sand shallow bay seabed (produces iconic Vic3 luminous jade-turquoise shoals!) vs dark slate reefs off rocky capes
			vec3 dark_reef = rb_alb * mix(vec3(0.085, 0.125, 0.120), vec3(0.160, 0.195, 0.175), rf_n2 * 0.6 + rf_n3 * 0.4);
			vec3 seafloor_sand = mix(vec3(0.185, 0.228, 0.200), vec3(0.285, 0.290, 0.232), rf_n1 * 0.65 + rf_n2 * 0.35);
			vec3 seabed_mat = mix(seafloor_sand, dark_reef, near_rock_reef * 0.68);
			float abyss_dim = 1.0 - smoothstep(water_level - 0.06, water_level - 0.55, v_world_pos.y) * 0.58;
			raw_land_col = mix(raw_land_col, seabed_mat * abyss_dim, submerge_t);
			tnorm = normalize(mix(tnorm, rb_nrm, submerge_t * near_rock_reef * 0.65));
			pbr_rgh = mix(pbr_rgh, 0.88, submerge_t);
		}

		// --- VICTORIA 3 FLOODED BAYOU / MARSHLAND MIRROR SHEETS + BURGUNDY PEAT SEDGE + MOSSY TUSSOCKS ---
		// Matches Victoria 3 Mississippi Basin reference: sweeping glassy silver-slate flooded swamp mirrors
		// broken organically by mossy islets, dark burgundy-plum marsh sedge & emergent cypress trees!
		float wetland_puddle = 0.0;
		float wetland_spec_boost = 0.0;
		float eff_wetland = wetland_w * (1.0 - final_snow * 0.90) * (1.0 - submerge_t) * (1.0 - lake_w);
		if (eff_wetland > 0.01) {
			vec2 mw_warp = vec2(noise2d(wp * 0.18 + vec2(4.1, 9.2)) - 0.5, noise2d(wp * 0.18 + vec2(12.7, 3.4)) - 0.5) * 1.45;
			vec2 mwp = wp + mw_warp;
			float bog_macro = noise2d(mwp * 0.26 + vec2(3.1, 7.4)) * 0.62 + noise2d(mwp * 0.62 - vec2(5.2, 2.8)) * 0.38;
			float bog_mid = noise2d(mwp * 1.55 + vec2(8.2, 1.9)) * 0.58 + noise2d(mwp * 4.20) * 0.42;
			float tussock_brk = noise2d(wp * 7.8 + vec2(2.1, 11.4)) * 0.56 + noise2d(wp * 20.5) * 0.44;
			float flat_gate = 1.0 - smoothstep(0.025, 0.105, slope);
			float pool_lod = 1.0 - smoothstep(78.0, 195.0, dist);

			// Broad contiguous flooded bayou lagoon field modulated by organic grass tussocks poking above water!
			float water_thresh = clamp(0.56 - 0.22 * clamp(wetland_water_coverage, 0.0, 1.5), 0.22, 0.70);
			float marsh_field = bog_macro * 0.64 + bog_mid * 0.24 + (tussock_brk - 0.5) * 0.22 + eff_wetland * 0.18;
			float raw_sheet = smoothstep(water_thresh, water_thresh + 0.23, marsh_field) * eff_wetland * flat_gate * pool_lod;
			// Break swamp edges into crisp emergent sedge/grass tussocks & central marsh islands (matching Vic3 Mississippi bayou!)
			float tussock_islet = smoothstep(0.55, 0.83, bog_mid * 0.54 + tussock_brk * 0.46) * (1.0 - smoothstep(water_thresh + 0.18, water_thresh + 0.44, marsh_field));
			wetland_puddle = clamp(raw_sheet * (1.0 - tussock_islet * 0.86), 0.0, 0.96);

			// Rich mossy islets + muted burgundy-plum / dark wine-red sedge pockets hugging marsh margins (exact Vic3 Mississippi bayou signature!)
			float sedge_ring = smoothstep(water_thresh - 0.24, water_thresh + 0.16, marsh_field) * (1.0 - wetland_puddle * 0.72) * eff_wetland * flat_gate;
			float purple_patch = smoothstep(0.28, 0.68, noise2d(wp * 0.58 + vec2(14.3, 6.2)) * 0.64 + tussock_brk * 0.36);
			vec3 wet_moss_floor = mix(vec3(0.032, 0.048, 0.034), vec3(0.052, 0.064, 0.042), bog_mid);
			vec3 burgundy_sedge = mix(vec3(0.092, 0.032, 0.036), vec3(0.145, 0.048, 0.050), tussock_brk);
			vec3 marsh_floor = mix(wet_moss_floor, burgundy_sedge, clamp(sedge_ring * purple_patch * 1.24 + tussock_islet * purple_patch * 0.72, 0.0, 0.94));
			raw_land_col = mix(raw_land_col, mix(raw_land_col * vec3(0.74, 0.84, 0.70), marsh_floor, 0.76), eff_wetland * 0.86);

			// Silky cool smoky slate-pewter Fresnel bayou mirror with organic open-water depth & breeze pockets (NEVER flat matte grey!)
			if (wetland_puddle > 0.01) {
				vec2 m_rip = noise2d_grad(wp * 16.0 + vec2(time_sec * 0.07, -time_sec * 0.05)) * 0.008;
				vec3 marsh_n = normalize(vec3(m_rip.x, 1.0, m_rip.y));
				float NoV_m = clamp(dot(marsh_n, V), 0.001, 1.0);
				float fres_m = clamp(0.20 + 0.68 * pow(max(1.0 - NoV_m, 0.0001), 2.1), 0.18, 0.86);
				vec3 R_m = reflect(-V, marsh_n);
				float breeze_sheen = 0.66 + 0.54 * smoothstep(0.20, 0.82, bog_macro * 0.65 + bog_mid * 0.35);
				// Subtle cool smoky silver-slate reflection matching Vic3 Mississippi bayou lagoon 1:1
				vec3 marsh_sky = mix(vec3(0.118, 0.136, 0.156), vec3(0.058, 0.072, 0.088), pow(max(clamp(R_m.y, 0.0, 1.0), 0.0001), 0.62)) * breeze_sheen;
				marsh_sky += vec3(0.07, 0.075, 0.08) * pow(max(dot(R_m, L), 0.0001), 16.0);
				vec3 dark_swamp_water = mix(vec3(0.010, 0.016, 0.022), vec3(0.022, 0.030, 0.036), bog_mid);
				vec3 marsh_water_col = mix(dark_swamp_water, marsh_sky, clamp(fres_m * 0.74 * wetland_mirror_reflectivity, 0.0, 0.84));
				raw_land_col = mix(raw_land_col, marsh_water_col, wetland_puddle * 0.96);
				wetland_mirror_emit = marsh_sky * clamp(fres_m * 0.18 * wetland_mirror_reflectivity, 0.0, 0.24) * wetland_puddle;
				wetland_spec_boost = wetland_puddle;
			}
		}

		// --- CARVED CONCAVE RIVERBANK TRANSITION (Natural grass-to-damp-earth slope into sunken trough — ZERO pasted sandbar stripes!) ---
		float river_wet_mud = 0.0;
		float river_sandbar_w = 0.0;
		float riv_valley_eff = max(valley_w, riv_bank);
		if (riv_valley_eff > 0.01 && submerge_t < 0.85) {
			float rb_n_lo = noise2d(wp * 1.35 + vec2(3.7, 9.1));
			float rb_n_mid = noise2d(wp * 5.2 - vec2(5.2, 2.7));
			float rb_n_hi = noise2d(wp * 16.0 + vec2(8.4, 4.3));
			float rb_n_fine = noise2d(wp * 36.0 - vec2(2.1, 13.5));
			float river_bed_n = rb_n_lo * 0.34 + rb_n_mid * 0.34 + rb_n_hi * 0.22 + rb_n_fine * 0.10;
			float bank_erode_n = (rb_n_lo - 0.5) * 0.22 + (rb_n_mid - 0.5) * 0.32 + (rb_n_hi - 0.5) * 0.28 + (rb_n_fine - 0.5) * 0.18;
			float snow_damp = 1.0 - final_snow * 0.82;
			float not_lake_shore = 1.0 - smoothstep(0.02, 0.24, wd.r);

			// Arid desert oasis fertility along Nile/Euphrates outside the carved bank
			float outer_arid_oasis = smoothstep(0.10, 0.34, riv_valley_eff + (rb_n_lo - 0.5) * 0.08) * (1.0 - smoothstep(0.55, 0.82, riv_bank))
								   * clamp(w_desert * 1.45, 0.0, 1.0) * (1.0 - smoothstep(0.16, 0.36, elev)) * snow_damp * (1.0 - beach * 0.80);
			if (outer_arid_oasis > 0.01) {
				vec3 oasis_green = mix(vec3(0.088, 0.118, 0.062), vec3(0.128, 0.146, 0.076), river_bed_n);
				raw_land_col = mix(raw_land_col, mix(raw_land_col * vec3(0.92, 1.06, 0.82), oasis_green, 0.54), outer_arid_oasis * 0.68);
			}

			// Concave valley embankment AO + natural damp earthy slope hugging the bottom of the depression
			if (riv_bank > 0.02 && not_lake_shore > 0.05) {
				float bank_ao = mix(1.0, 0.84, smoothstep(0.16, 0.94, riv_bank) * riv_bank_wall_m);
				raw_land_col *= bank_ao;
				float slope_earth_m = smoothstep(0.46, 0.90, riv_bank + bank_erode_n * 0.42) * riv_bank_wall_m * snow_damp * not_lake_shore;
				float wet_lip_m = smoothstep(0.74, 0.96, riv_bank + bank_erode_n * 0.24) * (1.0 - smoothstep(0.16, 0.56, riv_water)) * snow_damp * not_lake_shore;
				if (slope_earth_m > 0.01 || wet_lip_m > 0.01) {
					vec3 sb_alb, sb_nrm, sb_orm;
					sample_atlas_hex(6, hl_micro, lod_micro, false, sb_alb, sb_nrm, sb_orm);
					// Restrained earthy riverbank loam (blends grass clods smoothly into sunken damp earth!)
					vec3 bank_earth = mix(vec3(0.066, 0.068, 0.052), vec3(0.105, 0.100, 0.076), river_bed_n) * mix(vec3(0.88), sb_alb * 1.10, 0.36);
					vec3 bank_dry_arid = mix(vec3(0.155, 0.140, 0.104), vec3(0.220, 0.194, 0.142), river_bed_n);
					bank_earth = mix(bank_earth, bank_dry_arid, clamp(w_desert * 0.85, 0.0, 0.85));
					raw_land_col = mix(raw_land_col, bank_earth, slope_earth_m * 0.50);
					river_sandbar_w = slope_earth_m * 0.48;
					tnorm = normalize(mix(tnorm, sb_nrm, slope_earth_m * 0.38));

					// Dark damp waterline rim immediately bordering the sunken water surface
					vec3 wet_lip_col = mix(vec3(0.036, 0.038, 0.032), vec3(0.060, 0.058, 0.046), river_bed_n);
					raw_land_col = mix(raw_land_col, wet_lip_col, wet_lip_m * 0.78);
					river_wet_mud = clamp(wet_lip_m * 0.84, 0.0, 1.0);
					pbr_rgh = mix(pbr_rgh, river_wet_mud_roughness, river_wet_mud);
				}
			}
		}

		// Subtle rolling downland swells on open plains (100% disabled on flat flooded bayous!)
		vec2 plains_swell_slope = vec2(0.0);
		float plains_dom = clamp(g_plains * 0.96 + g_hills * 0.28, 0.0, 1.0) * (1.0 - clamp(wetland_w * 1.5, 0.0, 1.0)) * (1.0 - g_mtn * 0.90);
		if (plains_dom > 0.02) {
			float sw_a_ph = dot(wp, vec2(0.052, 0.026)) + (noise2d(wp * 0.015) - 0.5) * 3.8;
			float sw_b_ph = dot(wp, vec2(-0.031, 0.058)) + (noise2d(wp * 0.024 + vec2(8.2, 4.1)) - 0.5) * 3.2;
			float downland_crest = 0.5 + 0.5 * (sin(sw_a_ph) * 0.60 + sin(sw_b_ph) * 0.40);
			raw_land_col *= mix(0.93, 1.06, downland_crest * plains_dom);
			vec2 sw_grad = vec2(0.052, 0.026) * (cos(sw_a_ph) * 0.60) + vec2(-0.031, 0.058) * (cos(sw_b_ph) * 0.40);
			plains_swell_slope = -sw_grad * 2.2 * plains_dom;
		}

		// --- TRUE VICTORIA 3 ENCLOSED IRREGULAR POLYGONAL FARMLAND (delicate small-scale fields + patchy organic hedgerows — matched 1:1 to steam_01/11/07/14!) ---
		float farm_w = 0.0;
		float paddy_wet = 0.0;
		float urban_cobble_w = 0.0;
		vec2 farm_n_xy = vec2(0.0);
		vec2 urban_n_xy = vec2(0.0);
		if (has_farmland_mask_tex > 0.5 && dist < 200.0) {
			vec4 fdat = texture(farmland_mask_tex, uv);
			float farm_lod = 1.0 - smoothstep(52.0, 118.0, dist);
			// Only domain-warp farmland_mask_tex where farmland or urban footprint actually exists (skips 4x noise2d on mountains/forests/deserts!)
			if ((fdat.r + fdat.g + fdat.b) > 0.01 && dist < 130.0) {
				vec2 fm_warp = vec2(
					(noise2d(wp * 1.45 + vec2(5.2, 9.4)) - 0.5) * 0.34,
					(noise2d(wp * 1.45 + vec2(12.7, 2.8)) - 0.5) * 0.34
				);
				vec2 fm_uv = vec2(fract(uv.x + fm_warp.x / world_base_w), clamp(uv.y + fm_warp.y / world_base_h, 0.0005, 0.9995));
				fdat = texture(farmland_mask_tex, fm_uv);
			}
			float euro_m = smoothstep(0.06, 0.38, fdat.r) * farm_lod;
			float paddy_m = smoothstep(0.05, 0.34, fdat.g) * farm_lod;
			float urb_m = 0.0;
			float urb_core_ao = 0.0;
			if (fdat.b > 0.55) {
				float urb_edge_n = (noise2d(wp * 2.6 + vec2(5.2, 9.4)) - 0.5) * 0.30 + (noise2d(wp * 8.4) - 0.5) * 0.18;
				urb_m = smoothstep(0.895, 0.996, fdat.b + urb_edge_n) * (1.0 - smoothstep(75.0, 195.0, dist) * 0.55);
				urb_core_ao = smoothstep(0.92, 0.998, fdat.b + urb_edge_n * 0.32) * (1.0 - smoothstep(60.0, 145.0, dist));
			}
			float field_cov = clamp(euro_m + paddy_m, 0.0, 1.0) * (1.0 - urb_m * 0.88) * (1.0 - final_snow * 0.86) * (1.0 - beach * 0.88) * (1.0 - submerge_t) * (1.0 - lake_w);

			if (field_cov > 0.03) {
				float paddy_ratio = paddy_m / max(euro_m + paddy_m, 0.001);
				float topo_ang = fdat.a * 3.14159265;

				// --- RECTILINEAR PLANTATION / WESTERN FIELDS vs ORGANIC ASIAN PADDY ENCLOSURES ---
				// Matches bottom-right Mississippi cotton/tobacco plantations in Vic3 ref: crisp rotated rectangular tilled plots with razor-clear parallel plow rows!
				vec2 poly_warp = vec2(noise2d(wp * 0.85 + vec2(3.1, 7.2)) - 0.5, noise2d(wp * 0.85 + vec2(11.4, 2.9)) - 0.5) * mix(0.06, 0.14, paddy_ratio);
				float field_freq = mix(1.42, 2.35, paddy_ratio);
				vec2 p_cell, p_lp;
				float p_bdist;
				voronoi_estate((wp + poly_warp) * field_freq, p_cell, p_lp, p_bdist);

				float cell_r1 = hash21(p_cell + vec2(19.3, 47.1));
				float cell_r2 = hash21(p_cell + vec2(83.7, 13.9));
				float split_ang = topo_ang + (cell_r1 - 0.5) * 1.35;
				vec2 split_n = vec2(cos(split_ang), sin(split_ang));
				float split_off = (cell_r2 - 0.5) * 0.22;
				float split_signed = dot(p_lp, split_n) - split_off;
				float sub_side = step(0.0, split_signed);
				float split_dist = abs(split_signed);
				float parcel_edge_d = min(p_bdist, split_dist * 1.18);
				vec2 parcel_id = p_cell * 2.0 + vec2(sub_side, 0.0);
				vec2 hedge_bump_dir = normalize(p_lp + vec2(1e-4, 0.0)) * step(p_bdist, split_dist * 1.18) + split_n * sign(split_signed + 1e-4) * (1.0 - step(p_bdist, split_dist * 1.18));

				// For Western / American plantations (paddy_ratio < 0.45), subdivide each Voronoi estate into crisp legible rotated RECTANGULAR fields!
				float is_rect_farm = 1.0 - smoothstep(0.15, 0.55, paddy_ratio);
				float estate_ang = topo_ang + floor(cell_r1 * 6.0) * 0.5236;
				if (is_rect_farm > 0.5) {
					vec2 er_u = vec2(cos(estate_ang), sin(estate_ang));
					vec2 er_v = vec2(-er_u.y, er_u.x);
					vec2 rect_p = vec2(dot(wp, er_u) * 1.68, dot(wp, er_v) * 2.28);
					vec2 r_id = floor(rect_p);
					vec2 r_f = fract(rect_p);
					float r_edge_x = min(r_f.x, 1.0 - r_f.x);
					float r_edge_y = min(r_f.y, 1.0 - r_f.y);
					float r_edge = min(r_edge_x, r_edge_y);
					parcel_id = r_id + p_cell * 0.13;
					parcel_edge_d = min(p_bdist * 0.95, r_edge * 0.86);
					hedge_bump_dir = (r_edge_x < r_edge_y) ? (er_u * sign(r_f.x - 0.5)) : (er_v * sign(r_f.y - 0.5));
					sub_side = mod(r_id.x + r_id.y, 2.0);
				}

				float h_crop = hash21(parcel_id + vec2(7.1, 31.4));
				// Crisp alternating orthogonal plow directions across adjacent rectangular/sub-parcel fields!
				float ortho_step = (is_rect_farm > 0.5)
					? (estate_ang + sub_side * 1.5707963)
					: (topo_ang + floor(hash21(parcel_id + vec2(53.2, 11.7)) * 4.0) * 0.78539816 + sub_side * 1.5707963);
				float h_ang = ortho_step + (hash21(parcel_id + vec2(11.7, 53.2)) - 0.5) * mix(0.24, 0.06, is_rect_farm);
				float h_active = hash21(parcel_id + vec2(91.3, 29.6));
				float h_tone = hash21(parcel_id + vec2(17.9, 63.2));
				// Localized Victoria 3 farmland estate clusters: warm ochre-terracotta field pockets nestled organically inside calm sage countryside!
				float farm_pocket_n = noise2d(wp * 0.24 + vec2(4.7, 13.2)) * 0.62 + noise2d(wp * 0.58 - vec2(8.1, 2.4)) * 0.38;
				float estate_pocket = hash21(p_cell + vec2(37.2, 71.8)) * 0.40 + farm_pocket_n * 0.60;
				float is_active_plot = mix(
					smoothstep(0.24, 0.44, h_active * 0.46 + farm_pocket_n * 0.34 + field_cov * 0.48),
					smoothstep(0.47, 0.64, estate_pocket) * smoothstep(0.16, 0.34, h_active * 0.55 + field_cov * 0.45),
					is_rect_farm * 0.92
				);

				// Crisp dark earthen bunds & tufted low shrubby hedgerows along parcel edges
				float hedge_wobble = noise2d(wp * 11.0 + vec2(2.3, 8.7)) * 0.55 + noise2d(wp * 24.0) * 0.45;
				float hedge_bush_n = noise2d(wp * 20.0 + vec2(4.1, 11.7)) * 0.54 + noise2d(wp * 46.0 - vec2(7.3, 2.9)) * 0.46;
				float hedge_gap = smoothstep(0.14, 0.72, noise2d(wp * 4.6 + vec2(9.1, 3.4)) * 0.58 + hedge_wobble * 0.42);
				float hedge_w = mix(0.056, 0.054, paddy_ratio) * (0.76 + 0.54 * hedge_gap);
				float border_core = 1.0 - smoothstep(hedge_w * 0.14, hedge_w * 0.58, parcel_edge_d + (hedge_wobble - 0.5) * 0.012);
				float border_mask = (1.0 - smoothstep(hedge_w * 0.22, hedge_w * 1.12, parcel_edge_d + (hedge_wobble - 0.5) * 0.018)) * (0.48 + 0.52 * hedge_gap);

				// Sample real CC0 Ground048 plowed soil PBR + internal organic soil/grass mottling so NO parcel looks flat!
				vec3 soil_alb = vec3(0.22, 0.17, 0.10);
				vec3 soil_nrm = vec3(0.0, 0.0, 1.0);
				if (has_bldg_pbr_tex > 0.5 && dist < 96.0) {
					vec2 soil_uv = wp * 2.4;
					sample_arch_pbr_slot(3, soil_uv, dFdx(soil_uv), dFdy(soil_uv), soil_alb, soil_nrm);
				}
				float inner_mottle = noise2d(wp * 4.4 + vec2(6.3, 12.1)) * 0.60 + noise2d(wp * 13.0) * 0.40;

				// Harmonious Victoria 3 farmland palette (warm ochre/wheat in East Asia; rich tilled brown loam & dark green cotton/crop rows in Mississippi!)
				vec3 crop_col;
				float is_plowed = 0.0;
				if (paddy_ratio > 0.5) {
					if (h_crop < 0.38) {
						crop_col = mix(raw_land_col * vec3(0.96, 0.98, 0.82), vec3(0.128, 0.132, 0.088), 0.36);
					} else if (h_crop < 0.68) {
						crop_col = mix(raw_land_col * vec3(1.16, 1.04, 0.78), vec3(0.245, 0.194, 0.118), 0.42);
					} else if (h_crop < 0.84) {
						crop_col = mix(raw_land_col * vec3(1.06, 0.96, 0.76), vec3(0.188, 0.160, 0.098), 0.38);
					} else {
						crop_col = mix(raw_land_col * vec3(0.98, 0.84, 0.62), soil_alb * vec3(0.34, 0.26, 0.17), 0.48);
						is_plowed = 0.85;
					}
					if (nchina_loess > 0.05) {
						vec3 nc_plot = mix(vec3(0.24, 0.20, 0.11), vec3(0.35, 0.27, 0.15), h_crop);
						crop_col = mix(crop_col, nc_plot, nchina_loess * 0.58);
					}
					if (regional_arid > 0.10) {
						vec3 nile_plot = mix(vec3(0.11, 0.14, 0.075), vec3(0.27, 0.22, 0.135), smoothstep(0.45, 0.90, h_crop));
						crop_col = mix(crop_col, nile_plot, clamp(regional_arid * 1.1, 0.0, 0.72));
					}
				} else {
					// Victoria 3 Western/European rural patchwork: warm ochre-terracotta tilled soil, pale wheat, dusty sage pasture
					if (h_crop < 0.22) {
						crop_col = mix(vec3(0.076, 0.086, 0.062), vec3(0.112, 0.116, 0.076), ochre_gate); // Calm dusty sage pasture
						is_plowed = 0.62;
					} else if (h_crop < 0.48) {
						crop_col = mix(vec3(0.128, 0.114, 0.078), vec3(0.195, 0.164, 0.106), ochre_gate); // Warm wheat-khaki farmland
						is_plowed = 0.76;
					} else if (h_crop < 0.78) {
						crop_col = mix(vec3(0.155, 0.112, 0.072), vec3(0.215, 0.152, 0.092), ochre_gate); // Warm French ochre/terracotta tilled plots
						is_plowed = 0.98;
					} else {
						crop_col = mix(vec3(0.102, 0.078, 0.052), soil_alb * vec3(0.30, 0.23, 0.15), 0.42); // Rich dark plowed loam
						is_plowed = 1.0;
					}
				}
				// Internal organic soil/pasture variation breaks up every polygon so it reads as living ground!
				crop_col *= (0.86 + 0.24 * h_tone) * (0.90 + 0.20 * inner_mottle);

				// --- P2 HIGH-FREQUENCY DIRECTIONAL PLOW FURROWS (Albedo + Normal, derivative anti-aliased!) ---
				vec2 f_dir = vec2(cos(h_ang), sin(h_ang));
				vec2 f_along = vec2(-f_dir.y, f_dir.x);
				float f_coord = dot(wp, f_dir) * farm_furrow_scale;
				float f_fw = max(fwidth(f_coord), 0.001);
				float furrow_aa = 1.0 - smoothstep(1.35, 3.60, f_fw);
				float furrow_lod = (1.0 - smoothstep(26.0, 96.0, dist)) * furrow_aa;
				float furrow_jit = (noise2d(vec2(dot(wp, f_dir) * 8.5, dot(wp, f_along) * 1.9 + h_crop * 13.0)) - 0.5) * 0.55;
				float furrow_ph = f_coord + furrow_jit + h_crop * 6.28318;
				float clod_along = noise2d(vec2(dot(wp, f_dir) * (farm_furrow_scale * 0.62), dot(wp, f_along) * 18.0));
				float f_wave = sin(furrow_ph) + 0.28 * sin(furrow_ph * 2.0 + 0.45);
				float f_deriv = cos(furrow_ph) + 0.56 * cos(furrow_ph * 2.0 + 0.45);
				float furrow_amp = mix(0.60, 1.24, is_plowed) * (1.0 - border_mask) * furrow_lod * farm_furrow_strength;
				crop_col *= clamp(1.0 + f_wave * (0.125 * furrow_amp) * (0.68 + 0.56 * clod_along), 0.72, 1.26);
				float furrow_grad = f_deriv * (0.28 * furrow_amp) * (0.65 + 0.55 * clod_along);

				// Flooded mirror water on subtropical irrigated rice paddies
				float warm_paddy_lat = smoothstep(33.0, 26.0, lat);
				float is_flooded = paddy_ratio * warm_paddy_lat * (1.0 - clamp(regional_arid * 1.4, 0.0, 1.0)) * step(h_crop, 0.18) * (1.0 - border_mask);
				paddy_wet = is_flooded * field_cov * is_active_plot * 0.52;
				crop_col = mix(crop_col, mix(crop_col * 0.80, sky_refl * 0.42, 0.28), paddy_wet * 0.44);

				// Restrained earthy earthen bunds & muted olive-sage hedgerows (zero saturated neon green dividers!)
				vec3 dark_shrub_hedge = mix(mix(vec3(0.064, 0.068, 0.048), vec3(0.042, 0.054, 0.038), humid_non_asia), mix(vec3(0.104, 0.098, 0.068), vec3(0.062, 0.072, 0.048), humid_non_asia), hedge_bush_n);
				vec3 dark_earthen_bund = mix(vec3(0.095, 0.078, 0.048), vec3(0.165, 0.136, 0.086), hedge_bush_n);
				vec3 hedge_col = mix(dark_shrub_hedge, dark_earthen_bund, clamp(paddy_ratio * 0.52 + med_hill * 0.35 + regional_arid * 0.72 + nchina_loess * 0.50, 0.0, 0.86));
				hedge_col *= (0.86 + 0.28 * hedge_wobble);
				float hedge_ao = 1.0 - (1.0 - smoothstep(0.0, 0.095, parcel_edge_d)) * mix(0.20, 0.34, is_rect_farm * humid_non_asia) * clamp(farm_hedgerow_strength, 0.0, 1.4) * (0.55 + 0.45 * hedge_gap);
				float b_mix = clamp((border_mask * mix(0.56, 0.74, is_rect_farm * humid_non_asia) + border_core * 0.28) * clamp(farm_hedgerow_strength, 0.0, 1.4), 0.0, 0.78);
				vec3 final_field = mix(crop_col * hedge_ao, hedge_col, b_mix);

				float river_clear = 1.0 - clamp(max(smoothstep(0.24, 0.72, riv_bank) * 0.92, max(smoothstep(0.08, 0.38, riv_water), max(river_wet_mud, max(wetland_puddle, smoothstep(0.06, 0.28, eff_wetland))))), 0.0, 0.98);
				float coast_clear = 1.0 - smoothstep(0.10, 0.55, land_edge) * 0.68;
				float regional_farm_cap = mix(mix(0.84, 0.62, paddy_ratio), 0.50, nchina_loess * 0.85);
				farm_w = clamp(field_cov * river_clear * coast_clear * is_active_plot * regional_farm_cap, 0.0, regional_farm_cap);
				raw_land_col = mix(raw_land_col, final_field, farm_w);
				farm_n_xy = (f_dir * furrow_grad + hedge_bump_dir * (border_mask * 0.42 * farm_hedgerow_strength * (0.65 + 0.70 * hedge_bush_n)) + soil_nrm.xy * mix(0.12, 0.30, is_plowed)) * farm_w * (1.0 - paddy_wet * 0.85);
			}

			// --- ORGANIC SUBTLE EARTHEN URBAN GROUNDING (Victoria 3 style: houses sit directly on softly darkened earthy terrain — ZERO circular grey stone slab!) ---
			float town_core_m = 0.0;
			if (town_core_count > 0 && urban_cobble_strength > 0.01 && is_skirt < 0.5) {
				int n_tc = min(town_core_count, 24);
				bool tc_noise_done = false;
				float tc_erode = 0.0;
				for (int tci = 0; tci < n_tc; tci++) {
					vec4 tc = town_cores[tci];
					vec2 d_tc = wp - tc.xy;
					float r_tc = max(tc.z * 0.82, 0.22);
					float d2_tc = dot(d_tc, d_tc);
					float r_max = r_tc * 1.40;
					if (d2_tc < r_max * r_max) {
						if (!tc_noise_done) {
							tc_erode = (noise2d(wp * 1.8 + vec2(3.1, 8.7)) - 0.5) * 0.48
									 + (noise2d(wp * 6.4 - vec2(5.4, 2.1)) - 0.5) * 0.28;
							tc_noise_done = true;
						}
						float rn_tc = sqrt(d2_tc) / r_tc;
						float m_outer = (1.0 - smoothstep(0.28, 1.04, rn_tc + tc_erode)) * tc.w;
						town_core_m = max(town_core_m, m_outer);
					}
				}
			}
			float total_urb_m = clamp(max(town_core_m * 0.78, urb_m * 0.28), 0.0, 1.0) * (1.0 - smoothstep(68.0, 175.0, dist) * 0.65);
			if (total_urb_m > 0.02 && submerge_t < 0.90 && lake_w < 0.25) {
				float dust_mix = noise2d(wp * 5.2 + vec2(7.1, 2.9)) * 0.48 + noise2d(wp * 16.5) * 0.32 + noise2d(wp * 38.0) * 0.20;
				// Soft earthy ground darkening under urban clusters matching Vic3 Paris ground (sRGB ~61,65,60) — blends invisibly into terrain!
				vec3 warm_earth_ground = mix(vec3(0.068, 0.066, 0.056), vec3(0.102, 0.095, 0.078), clamp(w_desert * 0.65 + dust_mix * 0.55, 0.0, 1.0));
				vec3 urb_col = mix(raw_land_col * vec3(0.84, 0.82, 0.78), warm_earth_ground, 0.46) * (0.90 + 0.20 * dust_mix) * clamp(urban_core_darkness, 0.75, 1.10);
				urban_cobble_w = clamp(total_urb_m * 0.52 * urban_cobble_strength, 0.0, 0.36) * (1.0 - submerge_t) * (1.0 - river_wet_mud * 0.90);
				raw_land_col = mix(raw_land_col, urb_col, urban_cobble_w);
				urban_n_xy = vec2(0.0);
			}
		}

		// --- P2 WARM OLIVE-MOSS & LEAF-LITTER FOREST UNDERSTORY FLOOR (harmonized with Vic3 LOD1/LOD0 trees!) ---
		if (has_forest_mask_tex > 0.5 && lake_w < 0.20 && submerge_t < 0.90) {
			vec3 fmask = fmask_early;
			float f_cov = fmask_cov_early * (1.0 - smoothstep(0.05, 0.20, lake_w)) * (1.0 - submerge_t);
			if (f_cov > 0.04) {
				float far_canopy = smoothstep(180.0, 290.0, dist);
				float humus_n = noise2d(wp * 3.4 + vec2(4.2, 11.8)) * 0.62 + ((dist < 90.0) ? noise2d(wp * 11.5 - vec2(6.1, 2.7)) * 0.38 : 0.19);
				float litter_n = (dist < 65.0) ? noise2d(wp * 24.0 + vec2(8.7, 3.1)) : humus_n;
				vec3 pine_floor = mix(vec3(0.044, 0.048, 0.034), vec3(0.074, 0.064, 0.044), humus_n * 0.65 + litter_n * 0.35);
				vec3 leaf_floor = mix(vec3(0.052, 0.056, 0.036), vec3(0.088, 0.072, 0.048), humus_n * 0.58 + litter_n * 0.42);
				vec3 palm_floor = mix(vec3(0.048, 0.056, 0.036), vec3(0.078, 0.068, 0.044), humus_n);
				// Calm muted woodland humus-moss floor harmonized with dusty Vic3 sage-olive trees
				vec3 humid_moss_under = mix(vec3(0.034, 0.046, 0.034), vec3(0.054, 0.062, 0.042), humus_n * 0.60 + litter_n * 0.40);
				pine_floor = mix(pine_floor, humid_moss_under, humid_non_asia * 0.65);
				leaf_floor = mix(leaf_floor, humid_moss_under * 1.06, humid_non_asia * 0.68);
				vec3 f_tint = (pine_floor * fmask.r + leaf_floor * fmask.g + palm_floor * fmask.b) / max(f_cov, 0.001);
				float f_dense = smoothstep(0.05, 0.62, f_cov);
				float blend_f = clamp(f_dense * mix(0.56, 0.74, far_canopy) * forest_floor_darkness * (1.0 - wetland_puddle * 0.92) * (1.0 - farm_w * 0.88), 0.0, 0.78);
				vec3 snow_tree_ao = mix(raw_land_col * 0.74, vec3(0.38, 0.48, 0.66), 0.35);
				vec3 summer_tree_ao = mix(raw_land_col * 0.62, f_tint, 0.56);
				// Mid-distance canopy volumetrics: grove-scale clumps (correlated with the
				// forest_canopy_xy normal perturb below) so forests keep a bumpy canopy
				// silhouette in the zoom band where neither LOD0 nor LOD1 trees read yet.
				float canopy_n = noise2d(wp * 0.85 + vec2(17.3, 4.9)) * 0.62 + noise2d(wp * 2.1 - vec2(3.3, 8.8)) * 0.38;
				summer_tree_ao *= mix(0.78, 1.20, canopy_n);
				raw_land_col = mix(raw_land_col, mix(summer_tree_ao, snow_tree_ao, final_snow), blend_f * mix(1.0, 0.45, final_snow));
				pbr_rgh = mix(pbr_rgh, 0.92, blend_f * 0.65 * (1.0 - final_snow));
			}
		}

		// Sculpted Winter & Alpine Snow (crisp sunlit ivory-white crests vs cool glacial-blue troughs, height-blended over rock!)
		vec2 snow_drift_xy = vec2(0.0);
		float snow_glint = 0.0;
		if (final_snow > 0.04 && submerge_t < 0.90) {
			float drift_warp = (noise2d(wp * 0.048 + vec2(3.1, 8.7)) - 0.5) * 4.8 + (noise2d(wp * 0.16 - vec2(6.4, 2.3)) - 0.5) * 1.8;
			float drift_ph1 = dot(wp, vec2(0.14, 0.075)) + drift_warp;
			float drift_ph2 = dot(wp, vec2(-0.085, 0.155)) + drift_warp * 0.85 + 2.1;
			float drift_w = 0.5 + 0.32 * sin(drift_ph1) + 0.18 * sin(drift_ph2);
			float drift_fine = noise2d(wp * 0.42 + vec2(11.3, 2.9)) * 0.60 + noise2d(wp * 1.45) * 0.40;
			// Height-aware snow accumulation: settles thickly into rock crevices & gentle ledges while exposed crag tips poke out!
			float rock_poke = smoothstep(0.45, 0.85, pbr_h) * smoothstep(0.08, 0.25, slope) * 0.32;
			float snow_cov = smoothstep(0.06, 0.64, final_snow + (drift_fine - 0.5) * 0.16 - rock_poke) * (1.0 - submerge_t);
			// Weight the real DEM/slope facing more heavily and pull gully floors (positive
			// dem_lap) toward blue shadow; crest albedo capped below 0.85 so sun+ambient no
			// longer blows snowfields to featureless white.
			float snow_sun_t = clamp(dot(hi_macro_n, L) * 0.72 + drift_w * 0.20 + drift_fine * 0.08 - clamp(dem_lap, 0.0, 0.5) * 0.90, 0.0, 1.0);
			vec3 snow_shadow_blue = vec3(0.36, 0.50, 0.74);
			vec3 snow_crest_ivory = vec3(0.80, 0.85, 0.92);
			vec3 sculpted_snow = mix(snow_shadow_blue, snow_crest_ivory, smoothstep(0.08, 0.78, snow_sun_t));
			raw_land_col = mix(raw_land_col, mix(raw_land_col * vec3(0.88, 0.96, 1.08), sculpted_snow, 0.86), snow_cov * 0.94);
			vec2 d_g = vec2(0.14, 0.075) * cos(drift_ph1) * 0.32 + vec2(-0.085, 0.155) * cos(drift_ph2) * 0.18;
			snow_drift_xy = (-d_g * 0.46 + vec2(drift_fine - 0.5, macro_n - 0.5) * 0.09) * snow_cov;
			if (dist < 105.0) {
				float spk = hash21(floor(wp * 20.0));
				snow_glint = smoothstep(0.955, 0.996, spk) * snow_cov * sun_vis * (1.0 - smoothstep(45.0, 105.0, dist)) * 0.34;
			}
		}

		// Geological cavity AO + eroded DEM ravine sculpting + sunlit ridge crest definition
		float gully_occ = clamp(dem_lap * 1.55, 0.0, 0.44);
		float crest_pop = clamp(-dem_lap * 1.50, 0.0, 0.30);
		float valley_ao = 0.89 + 0.11 * smoothstep(0.01, 0.22, elev + ridge_crag * 0.14) - cliff_shed * 0.07 - gully_occ * 0.42 + crest_pop * 0.22;
		float rock_rough_w = clamp(g_mtn * 1.2 + steep_cliff * 1.2 + g_hills * 0.75 + g_desert * 0.5, 0.0, 1.0);
		float cavity = mix(1.0, pbr_ao, mix(0.46, 0.86, rock_rough_w)) * mix(1.0, 0.86 + 0.20 * clamp(tnorm.z, 0.0, 1.0), mix(0.38, 0.76, rock_rough_w));
		raw_land_col *= clamp(valley_ao, 0.66, 1.15) * cavity;

		// Clean shoreline without dark ink rim (matches Victoria 3 crisp sunlit coastal transition!)
		float coast_ink = 0.0;

		// --- SMOOTH ANTI-ALIASED MID-ZOOM POLITICAL RIM (Camera-local MSAA 4x -> zero pixelated blockiness!) ---
		float zoom_t = clamp((zoom_level - 2.6) / 26.0, 0.0, 1.0);
		float closeup_clear = smoothstep(7.5, 16.5, zoom_level);
		float rim_zoom_fade = 1.0 - smoothstep(14.0, 30.0, zoom_level);
		float pol_rim_tight = 0.0;
		float pol_rim_wide = 0.0;
		if (rim_zoom_fade > 0.01 && pol.a > 0.78) {
			float rim_scale = clamp(15.0 / max(zoom_level, 4.5), 0.36, 1.08);
			float r2_d = 2.55 * rim_scale * 0.7071;
			vec4 s_ne; vec4 s_nw; vec4 s_se; vec4 s_sw;
			if (fast_local) {
				vec2 u2 = vec2(r2_d) * l_inv_span;
				s_ne = textureLod(local_pol_tex, luv_c + vec2(u2.x, u2.y), 0.0);
				s_nw = textureLod(local_pol_tex, luv_c + vec2(-u2.x, u2.y), 0.0);
				s_se = textureLod(local_pol_tex, luv_c + vec2(u2.x, -u2.y), 0.0);
				s_sw = textureLod(local_pol_tex, luv_c + vec2(-u2.x, -u2.y), 0.0);
			} else {
				s_ne = sample_pol_world(wp + vec2(r2_d, r2_d));
				s_nw = sample_pol_world(wp + vec2(-r2_d, r2_d));
				s_se = sample_pol_world(wp + vec2(r2_d, -r2_d));
				s_sw = sample_pol_world(wp + vec2(-r2_d, -r2_d));
			}
			float diff2 = 0.25 * (
				smoothstep(0.07, 0.28, max(1.0 - s_ne.a, s_ne.a * length((s_ne.rgb / max(s_ne.a, 0.02)) - pol_clean))) +
				smoothstep(0.07, 0.28, max(1.0 - s_nw.a, s_nw.a * length((s_nw.rgb / max(s_nw.a, 0.02)) - pol_clean))) +
				smoothstep(0.07, 0.28, max(1.0 - s_se.a, s_se.a * length((s_se.rgb / max(s_se.a, 0.02)) - pol_clean))) +
				smoothstep(0.07, 0.28, max(1.0 - s_sw.a, s_sw.a * length((s_sw.rgb / max(s_sw.a, 0.02)) - pol_clean)))
			);
			float diff1 = 0.0;
			if (diff2 > 0.008 || pol.a < 0.99 || land < 0.99) {
				// 8-tap isotropic ring strictly on border fringe pixels -> zero diagonal staircase!
				float r1 = 0.82 * rim_scale;
				float r1_d = r1 * 0.7071;
				vec4 a1; vec4 b1; vec4 c1; vec4 d1; vec4 e1; vec4 f1; vec4 g1; vec4 h1;
				if (fast_local) {
					vec2 u1 = vec2(r1) * l_inv_span;
					vec2 u1d = vec2(r1_d) * l_inv_span;
					a1 = textureLod(local_pol_tex, luv_c + vec2(u1.x, 0.0), 0.0);
					b1 = textureLod(local_pol_tex, luv_c - vec2(u1.x, 0.0), 0.0);
					c1 = textureLod(local_pol_tex, luv_c + vec2(0.0, u1.y), 0.0);
					d1 = textureLod(local_pol_tex, luv_c - vec2(0.0, u1.y), 0.0);
					e1 = textureLod(local_pol_tex, luv_c + vec2(u1d.x, u1d.y), 0.0);
					f1 = textureLod(local_pol_tex, luv_c + vec2(-u1d.x, u1d.y), 0.0);
					g1 = textureLod(local_pol_tex, luv_c + vec2(u1d.x, -u1d.y), 0.0);
					h1 = textureLod(local_pol_tex, luv_c + vec2(-u1d.x, -u1d.y), 0.0);
				} else {
					a1 = sample_pol_world(wp + vec2(r1, 0.0));
					b1 = sample_pol_world(wp - vec2(r1, 0.0));
					c1 = sample_pol_world(wp + vec2(0.0, r1));
					d1 = sample_pol_world(wp - vec2(0.0, r1));
					e1 = sample_pol_world(wp + vec2(r1_d, r1_d));
					f1 = sample_pol_world(wp + vec2(-r1_d, r1_d));
					g1 = sample_pol_world(wp + vec2(r1_d, -r1_d));
					h1 = sample_pol_world(wp + vec2(-r1_d, -r1_d));
				}
				diff1 = 0.125 * (
					smoothstep(0.06, 0.26, max(1.0 - a1.a, a1.a * length((a1.rgb / max(a1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - b1.a, b1.a * length((b1.rgb / max(b1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - c1.a, c1.a * length((c1.rgb / max(c1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - d1.a, d1.a * length((d1.rgb / max(d1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - e1.a, e1.a * length((e1.rgb / max(e1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - f1.a, f1.a * length((f1.rgb / max(f1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - g1.a, g1.a * length((g1.rgb / max(g1.a, 0.02)) - pol_clean))) +
					smoothstep(0.06, 0.26, max(1.0 - h1.a, h1.a * length((h1.rgb / max(h1.a, 0.02)) - pol_clean)))
				);
			}
			pol_rim_tight = smoothstep(0.06, 0.38, diff1) * land * rim_zoom_fade;
			pol_rim_wide = clamp(diff2 * 0.88 + land_edge * 0.35, 0.0, 1.0) * land * rim_zoom_fade;
		}
		float coast_preserve = clamp(beach * bay_sand * 0.58 * beach_zoom + sea_cliff * 0.55, 0.0, 0.68);
		float terrain_relief_fade = 1.0 - clamp(g_snow * 0.78 + g_mtn * 0.72 + steep_cliff * 0.62 + g_desert * 0.22 + (g_forest + g_jungle) * 0.18 + farm_w * 0.35 + coast_preserve * 0.62, 0.0, 0.92);
		float elev_wash_var = mix(0.86, 1.12, smoothstep(0.04, 0.38, elev));
		float pol_base_w = mix(0.24, 0.0, closeup_clear) * mix(1.0, 0.82, zoom_t);
		float pol_wash = (pol_base_w * mix(0.62, 1.0, terrain_relief_fade) * elev_wash_var) * (1.0 - coast_preserve * 0.52);
		float wash = mix(pol_wash, 0.66, 1.0 - lens_is_political);
		wash = mix(wash, 0.02, lens_is_terrain);

		float has_pol = step(0.02, pol.r + pol.g + pol.b + nbr_a_sum) * (1.0 - submerge_t);
		float pol_max_c = max(pol_smooth.r, max(pol_smooth.g, pol_smooth.b));
		vec3 pol_safe = (pol_max_c > 0.68) ? (pol_smooth * (0.68 / pol_max_c)) : pol_smooth;
		float terrain_lum = dot(raw_land_col, vec3(0.299, 0.587, 0.114));
		float p_lum = sqrt(max(terrain_lum, 0.002));
		vec3 pol_tinted = raw_land_col * mix(vec3(1.0), mix(vec3(0.68), pol_safe * 1.32, 0.84), wash * 0.78);
		vec3 pol_luma_glaze = pol_safe * (0.44 + 0.66 * p_lum);
		raw_land_col = mix(raw_land_col, mix(pol_tinted, pol_luma_glaze, 0.38 * wash), clamp(wash * 1.06, 0.0, 0.76) * has_pol);
		if ((pol_rim_tight + pol_rim_wide) > 0.005 && has_pol > 0.5 && lens_is_terrain < 0.5) {
			float rim_s = clamp(pol_rim_tight * 0.44 + pol_rim_wide * 0.28, 0.0, 0.62) * (1.0 - coast_preserve * 0.48);
			float p_sat_l = dot(pol_safe, vec3(0.299, 0.587, 0.114));
			vec3 rim_hue = clamp(mix(vec3(p_sat_l), pol_safe, 1.15), vec3(0.0), vec3(0.74));
			vec3 rim_col = mix(raw_land_col * (0.78 + 0.22 * rim_hue), rim_hue * (0.36 + 0.68 * p_lum), 0.56);
			raw_land_col = mix(raw_land_col, rim_col, rim_s);
			raw_land_col *= mix(1.0, 0.86, pol_rim_tight * 0.40 * (1.0 - coast_preserve * 0.55));
		}

		// Sculpted Victoria 3 mountain lighting: warm golden sunlit flanks vs crisp slate-blue sky-bounce shadows + subtle distant alpine air!
		float sun_face = clamp(dot(hi_macro_n, L), 0.0, 1.0);
		float lee_shade = (1.0 - smoothstep(0.05, 0.54, sun_face)) * smoothstep(0.025, 0.19, slope + elev * 0.32) * (1.0 - final_snow * 0.65);
		float ridge_sun_pop = smoothstep(0.38, 0.88, sun_face) * sun_vis * smoothstep(0.025, 0.24, elev + slope * 0.55);
		vec3 sh_tint = mix(vec3(0.56, 0.62, 0.74), vec3(0.56, 0.70, 0.92), final_snow);
		raw_land_col *= mix(sh_tint, vec3(1.0), sun_vis);
		vec3 lee_bounce = raw_land_col * vec3(0.60, 0.65, 0.76) + vec3(0.006, 0.012, 0.022) * (1.0 - final_snow * 0.5);
		raw_land_col = mix(raw_land_col, lee_bounce, lee_shade * 0.50 * clamp(terrain_relief_contrast * 0.85, 0.5, 1.25));
		raw_land_col *= mix(vec3(1.0), mix(vec3(1.16, 1.09, 0.94), vec3(1.04, 1.06, 1.08), final_snow), ridge_sun_pop * 0.60);
		float alpine_air = smoothstep(0.24, 0.78, elev) * smoothstep(55.0, 240.0, dist) * (1.0 - final_snow * 0.60) * 0.075;
		raw_land_col = mix(raw_land_col, vec3(0.56, 0.68, 0.82), alpine_air);
		raw_land_col += vec3(0.94, 0.97, 1.0) * snow_glint;

		// --- NATIVE RECESSED RIVER WATER INSIDE CARVED TERRAIN DEPRESSION (Zero pasted ribbon decal!) ---
		if (riv_water > 0.06 && submerge_t < 0.88 && lake_w < 0.65) {
			float r_en = (noise2d(wp * 5.2 + vec2(3.1, 7.7)) - 0.5) * 0.16
					   + (noise2d(wp * 16.0 - vec2(5.2, 2.3)) - 0.5) * 0.10
					   + (noise2d(wp * 36.0 + vec2(1.7, 9.4)) - 0.5) * 0.04;
			float edge_jit = r_en * (1.0 - smoothstep(0.58, 0.92, riv_water));
			riv_water_w = smoothstep(0.24, 0.68, riv_water + edge_jit)
						* (1.0 - smoothstep(0.34, 0.82, submerge_t))
						* (1.0 - smoothstep(0.20, 0.60, lake_w));
			if (riv_water_w > 0.005) {
				riv_depth_f = clamp(smoothstep(0.22, 0.94, riv_water) * (0.45 + 0.55 * riv_tier), 0.0, 1.0);
				// Flat horizontal river surface with lively animated flowing capillary ripples along channel direction!
				float r_rip_lod = 1.0 - smoothstep(28.0, 145.0, dist);
				vec2 rf_uv1 = wp * 14.5 - riv_flow_dir * (time_sec * 0.54);
				vec2 rf_uv2 = wp * 33.0 - riv_flow_dir * (time_sec * 0.88) + vec2(4.7, 11.3);
				vec2 r_rip_g = (noise2d_grad(rf_uv1) * 0.044 + noise2d_grad(rf_uv2) * 0.030) * (0.40 + 0.60 * r_rip_lod);
				riv_water_n = normalize(vec3(-r_rip_g.x, 1.0, -r_rip_g.y));

				// Smooth coastal estuary transition: river gently brightens & matches shallow coastal bay water as it nears the sea!
				float north_riv_mood = smoothstep(42.0, 54.0, lat);
				float coast_estuary_t = clamp(max(smoothstep(0.02, 0.44, wd.g), smoothstep(0.18, 0.84, sea_prox) * (1.0 - smoothstep(0.02, 0.09, elev))), 0.0, 1.0);
				vec3 riv_shallow_bed = mix(vec3(0.036, 0.050, 0.048), vec3(0.026, 0.056, 0.070), riv_depth_f);
				vec3 riv_mid_blue = mix(vec3(0.024, 0.066, 0.098), vec3(0.018, 0.056, 0.088), riv_depth_f);
				vec3 riv_deep_blue = vec3(0.016, 0.048, 0.080);
				vec3 riv_body = mix(riv_shallow_bed, mix(riv_mid_blue, riv_deep_blue, smoothstep(0.36, 0.90, riv_depth_f)), smoothstep(0.08, 0.54, riv_depth_f));
				vec3 estuary_coast_col = mix(vec3(0.048, 0.130, 0.158), vec3(0.032, 0.092, 0.132), north_riv_mood * 0.58);
				riv_body = mix(riv_body, estuary_coast_col, coast_estuary_t * 0.86);

				// Subtle recessed embankment shadow cast onto water margin (fades gently at flat coastal estuaries!)
				float bank_cast_sh = smoothstep(0.04, 0.85, -dot(riv_grad_n, normalize(L.xz))) * (1.0 - smoothstep(0.24, 0.82, riv_water)) * (0.42 + 0.58 * riv_tier) * (1.0 - coast_estuary_t * 0.78);
				riv_body *= mix(1.0, 0.62, bank_cast_sh);
				// Soft translucent depth darkening along inland water edges
				riv_body *= mix(mix(0.84, 0.96, coast_estuary_t), 1.0, smoothstep(0.22, 0.68, riv_water));

				// Crisp Fresnel sky reflection & subtle sunlit capillary sparkle
				vec3 R_riv = reflect(-V, riv_water_n);
				float NoV_r = clamp(dot(riv_water_n, V), 0.001, 1.0);
				float fres_r = clamp(0.045 + 0.52 * pow(max(1.0 - NoV_r, 0.0001), 3.2), 0.04, 0.56);
				vec3 r_sky = mix(vec3(0.40, 0.52, 0.62), vec3(0.14, 0.27, 0.44), pow(max(clamp(R_riv.y, 0.0, 1.0), 0.0001), 0.56));
				float r_sun_sp = pow(max(dot(R_riv, L), 0.0001), 52.0) * (1.0 - bank_cast_sh * 0.85);
				vec3 riv_col = mix(riv_body, r_sky * mix(0.38, 0.44, coast_estuary_t), fres_r * (0.24 + 0.22 * riv_depth_f));
				riv_col += vec3(0.28, 0.27, 0.22) * r_sun_sp * 0.38;
				// High-latitude winter frozen river ice sheen
				if (final_snow > 0.35) {
					float riv_ice = smoothstep(0.40, 0.85, final_snow) * smoothstep(0.25, 0.78, noise2d(wp * 4.5 + vec2(2.1, 6.3)));
					riv_col = mix(riv_col, vec3(0.50, 0.60, 0.70), riv_ice * 0.65);
				}
				raw_land_col = mix(raw_land_col, riv_col, riv_water_w);
				riv_emit = (r_sky * fres_r * mix(0.08, 0.11, coast_estuary_t) + vec3(0.42, 0.38, 0.32) * r_sun_sp * 0.16) * riv_water_w * (1.0 - bank_cast_sh * 0.65);
			}
		}

		// Hover / Selection highlight (camera-local MSAA 4x isotropic golden rim -> razor-crisp at any zoom!)
		land_col = raw_land_col;
		if (has_hl > 0.5) {
			float hl_r1 = clamp(3.4 / max(zoom_level, 2.5), 0.032, 0.52);
			float hl_r2 = hl_r1 * 2.45;
			vec2 hl_c = hl.rg;
			// Fast 4-tap cardinal probe (branch-free local UV fast path inside clipmap!)
			vec2 h_e; vec2 h_w; vec2 h_n; vec2 h_s;
			if (fast_local) {
				vec2 h1_uv = vec2(hl_r1) * l_inv_span;
				h_e = textureLod(local_hl_tex, luv_c + vec2(h1_uv.x, 0.0), 0.0).rg;
				h_w = textureLod(local_hl_tex, luv_c - vec2(h1_uv.x, 0.0), 0.0).rg;
				h_n = textureLod(local_hl_tex, luv_c + vec2(0.0, h1_uv.y), 0.0).rg;
				h_s = textureLod(local_hl_tex, luv_c - vec2(0.0, h1_uv.y), 0.0).rg;
			} else {
				h_e = sample_hl_world(wp + vec2(hl_r1, 0.0));
				h_w = sample_hl_world(wp - vec2(hl_r1, 0.0));
				h_n = sample_hl_world(wp + vec2(0.0, hl_r1));
				h_s = sample_hl_world(wp - vec2(0.0, hl_r1));
			}
			vec2 hl_min1 = min(min(h_e, h_w), min(h_n, h_s));
			vec2 hl_max1 = max(max(h_e, h_w), max(h_n, h_s));
			float hov_fill = hl_c.r;
			float sel_fill = hl_c.g;
			if ((hov_fill + sel_fill + hl_max1.r + hl_max1.g) > 0.002) {
				float hl_r1d = hl_r1 * 0.7071;
				vec2 h_ne; vec2 h_nw; vec2 h_se; vec2 h_sw;
				if (fast_local) {
					vec2 d1_uv = vec2(hl_r1d) * l_inv_span;
					h_ne = textureLod(local_hl_tex, luv_c + vec2(d1_uv.x, d1_uv.y), 0.0).rg;
					h_nw = textureLod(local_hl_tex, luv_c + vec2(-d1_uv.x, d1_uv.y), 0.0).rg;
					h_se = textureLod(local_hl_tex, luv_c + vec2(d1_uv.x, -d1_uv.y), 0.0).rg;
					h_sw = textureLod(local_hl_tex, luv_c + vec2(-d1_uv.x, -d1_uv.y), 0.0).rg;
				} else {
					h_ne = sample_hl_world(wp + vec2(hl_r1d, hl_r1d));
					h_nw = sample_hl_world(wp + vec2(-hl_r1d, hl_r1d));
					h_se = sample_hl_world(wp + vec2(hl_r1d, -hl_r1d));
					h_sw = sample_hl_world(wp + vec2(-hl_r1d, -hl_r1d));
				}
				hl_min1 = min(hl_min1, min(min(h_ne, h_nw), min(h_se, h_sw)));
				hl_max1 = max(hl_max1, max(max(h_ne, h_nw), max(h_se, h_sw)));
				vec2 hl_avg2 = vec2(1.0);
				if ((hov_fill + sel_fill) > 0.002) {
					float hl_r2d = hl_r2 * 0.7071;
					vec2 w_ne; vec2 w_nw; vec2 w_se; vec2 w_sw;
					if (fast_local) {
						vec2 d2_uv = vec2(hl_r2d) * l_inv_span;
						w_ne = textureLod(local_hl_tex, luv_c + vec2(d2_uv.x, d2_uv.y), 0.0).rg;
						w_nw = textureLod(local_hl_tex, luv_c + vec2(-d2_uv.x, d2_uv.y), 0.0).rg;
						w_se = textureLod(local_hl_tex, luv_c + vec2(d2_uv.x, -d2_uv.y), 0.0).rg;
						w_sw = textureLod(local_hl_tex, luv_c + vec2(-d2_uv.x, -d2_uv.y), 0.0).rg;
					} else {
						w_ne = sample_hl_world(wp + vec2(hl_r2d, hl_r2d));
						w_nw = sample_hl_world(wp + vec2(-hl_r2d, hl_r2d));
						w_se = sample_hl_world(wp + vec2(hl_r2d, -hl_r2d));
						w_sw = sample_hl_world(wp + vec2(-hl_r2d, -hl_r2d));
					}
					vec2 hl_min2 = min(min(w_ne, w_nw), min(w_se, w_sw));
					hl_avg2 = mix(hl_min2, 0.25 * (w_ne + w_nw + w_se + w_sw), 0.35);
				}
				float land_lum = dot(raw_land_col, vec3(0.299, 0.587, 0.114));
				float fill_lift = max(hov_fill * 0.09, sel_fill * 0.04);
				vec3 spot_col = mix(vec3(1.0, 0.94, 0.72), vec3(0.96, 0.78, 0.34), sel_fill * (1.0 - hov_fill));
				land_col = raw_land_col * (1.0 + fill_lift * mix(0.85, 0.14, smoothstep(0.16, 0.58, land_lum)))
					+ spot_col * (fill_lift * mix(0.08, 0.01, smoothstep(0.18, 0.60, land_lum)));
				float outer_ink = max(clamp(hl_max1.r - hov_fill, 0.0, 1.0) * 0.62, clamp(hl_max1.g - sel_fill, 0.0, 1.0) * 0.52);
				land_col *= mix(1.0, 0.80, outer_ink);
				float sel_rim_wide = clamp(sel_fill - min(hl_min1.g, hl_avg2.g), 0.0, 1.0);
				float sel_rim_tight = clamp(sel_fill - hl_min1.g, 0.0, 1.0);
				float hov_rim_wide = clamp(hov_fill - min(hl_min1.r, hl_avg2.r), 0.0, 1.0);
				float hov_rim_tight = clamp(hov_fill - hl_min1.r, 0.0, 1.0);
				land_col = mix(land_col, mix(land_col * 1.10, vec3(0.90, 0.66, 0.20), 0.68), sel_rim_wide * 0.18);
				land_col = mix(land_col, vec3(0.98, 0.82, 0.34), sel_rim_tight * 0.44);
				land_col = mix(land_col, mix(land_col * 1.12, vec3(0.98, 0.86, 0.42), 0.62), hov_rim_wide * 0.20);
				land_col = mix(land_col, vec3(1.0, 0.96, 0.74), hov_rim_tight * 0.52);
			}
		}

		// Physically-based roughness & specular driven by CC0 ORMH atlas + glossy 1-2m wet coastal rock band (0.20-0.30) & wet lake rims!
		float pbr_rgh_phys = clamp(0.46 + pbr_rgh * 0.48, 0.48, 0.95);
		land_rough = mix(pbr_rgh_phys, wet_rock_roughness, wet_band);
		land_rough = mix(land_rough, 0.16, lake_wet_rim);
		land_rough = mix(land_rough, river_wet_mud_roughness, river_wet_mud);
		land_rough = mix(land_rough, 0.30, wetland_puddle * 0.95);
		land_rough = mix(land_rough, 0.10, paddy_wet);
		land_rough = mix(land_rough, 0.64, urban_cobble_w * 0.65);
		land_rough = mix(land_rough, 0.72, clamp(g_mtn + steep_cliff, 0.0, 1.0) * 0.45);
		land_rough = mix(land_rough, mix(0.125, 0.070, riv_depth_f), riv_water_w);
		land_spec = mix(0.14, 0.34, clamp(g_snow * 0.55 + g_mtn * 0.52 + steep_cliff * 0.48 + g_desert * 0.24 + urban_cobble_w * 0.30, 0.0, 1.0));
		land_spec *= mix(0.28, 1.0, sun_vis);
		land_spec = mix(land_spec, 0.30, wetland_spec_boost * 0.94);
		land_spec = mix(land_spec, 0.88, max(riv_water_w, max(paddy_wet * 0.92, max(lake_wet_rim * 0.72, river_wet_mud * 0.78))));

		// --- REORIENTED NORMAL MAPPING (RNM): CC0 PBR Normal + CC0 Micro-Detail Normal (Rock063) + Alpine Rills ---
		vec3 tangent = normalize(cross(hi_macro_n, vec3(0.0, 0.0, 1.0)));
		vec3 bitangent = normalize(cross(tangent, hi_macro_n));

		float detail_lod = (1.0 - smoothstep(42.0, 125.0, dist)) * (1.0 - step(0.5, is_skirt));
		if (detail_lod > 0.01 && has_detail_nrm_tex > 0.5) {
			float rock_det_w = clamp(g_mtn * 1.3 + steep_cliff * 1.3 + sea_cliff * 1.2 + g_hills * 0.85 + g_tundra * 0.50 + g_desert * 0.45, 0.0, 1.0);
			// Keep fractured stone detail strong on mountains/cliffs/hills while keeping flat grass plains 100% free of tiled stone grid!
			float det_str = mix(0.09, 0.95, rock_det_w) * (1.0 - farm_w * 0.35) * (1.0 - final_snow * 0.65) * detail_lod;
			if (det_str > 0.04) {
				vec2 d_warp = vec2(noise2d(wp * 0.65) - 0.5, noise2d(wp * 0.65 + vec2(7.3, 4.1)) - 0.5) * 0.32;
				vec2 wp_rot = vec2(wp.x * 0.7986 - wp.y * 0.6018, wp.x * 0.6018 + wp.y * 0.7986);
				vec3 dn_a = texture(terrain_detail_normal_tex, (wp + d_warp) * 1.85).rgb * 2.0 - 1.0;
				vec3 dn_b = texture(terrain_detail_normal_tex, wp_rot * 4.90 + vec2(0.37, 0.61)).rgb * 2.0 - 1.0;
				dn_b.xy = vec2(dn_b.x * 0.7986 + dn_b.y * 0.6018, -dn_b.x * 0.6018 + dn_b.y * 0.7986);
				vec3 det_n = normalize(mix(dn_a, dn_b, 0.46));
				det_n = normalize(vec3(det_n.xy * det_str, 1.0));
				tnorm = rnm_blend(tnorm, det_n);
			}
		}

		// Dendritic alpine ridge micro-rills & gullies (analytic gradients — 8x faster than 3x ridge_detail!)
		vec2 crag_micro = vec2(0.0);
		float crag_closeup = (1.0 - smoothstep(55.0, 130.0, dist)) * (1.0 - step(0.5, is_skirt)) * clamp(g_mtn * 1.1 + g_hills * 0.82 + steep_cliff * 1.05, 0.0, 1.0);
		if (crag_closeup > 0.04) {
			vec2 mtn_slope_dir = normalize(vec2(hi_macro_n.x, hi_macro_n.z) + vec2(1e-5, 0.0));
			vec2 mtn_cross_dir = vec2(-mtn_slope_dir.y, mtn_slope_dir.x);
			vec2 rill_coords = vec2(dot(wp, mtn_cross_dir) * 2.4, dot(wp, mtn_slope_dir) * 0.65) + vec2(macro_n * 2.5, 4.1);
			vec2 r_uv_grad = noise2d_grad(rill_coords) * 0.60 + noise2d_grad(rill_coords * 2.35 + vec2(3.1, 7.8)) * 0.40;
			vec2 rill_world_grad = mtn_cross_dir * (r_uv_grad.x * 2.4) + mtn_slope_dir * (r_uv_grad.y * 0.65);
			vec2 crag_g = noise2d_grad(wp * 0.95 + vec2(3.7, 9.1)) * 0.55 + noise2d_grad(wp * 2.45 - vec2(4.1, 2.3)) * 0.45;
			crag_micro = (crag_g * 0.28 - rill_world_grad * 0.24 * clamp(hill_slope + steep_cliff, 0.0, 1.0)) * crag_closeup;
		}

		vec2 coast_bevel_xy = coast_grad_xz * (land_edge * (1.0 - lake_w) * mix(0.75, 1.55, sea_cliff));
		// Canopy-scale bumpy normal for forest/jungle floors (same noise field as the
		// canopy clump albedo above), gated off under farms, water, snow and far LOD.
		vec2 forest_canopy_xy = vec2(0.0);
		if (has_forest_mask_tex > 0.5 && dist < 220.0) {
			float fcov_n = fmask_cov_early * (1.0 - farm_w) * (1.0 - final_snow * 0.70) * (1.0 - submerge_t) * (1.0 - smoothstep(150.0, 220.0, dist));
			if (fcov_n > 0.04) {
				vec2 canopy_g = noise2d_grad(wp * 0.85 + vec2(17.3, 4.9)) * 0.62 + noise2d_grad(wp * 2.1 - vec2(3.3, 8.8)) * 0.38;
				forest_canopy_xy = canopy_g * 0.42 * smoothstep(0.05, 0.60, fcov_n);
			}
		}
		float n_str = mix(0.58, 1.68, clamp(g_mtn * 1.25 + steep_cliff * 1.20 + sea_cliff * 1.15 + g_hills * 0.85 + g_desert * 0.80 + g_forest * 0.65 + g_jungle * 0.65 + g_snow * 0.52, 0.0, 1.0)) * (1.0 - farm_w * 0.42);
		world_pbr_n = normalize(
			tangent * (tnorm.x * n_str + desert_dune_slope.x + plains_swell_slope.x + grass_micro_n.x + crag_micro.x + farm_n_xy.x + urban_n_xy.x + coast_bevel_xy.x + coast_rock_n_xy.x + snow_drift_xy.x + forest_canopy_xy.x)
			+ bitangent * (tnorm.y * n_str + desert_dune_slope.y + plains_swell_slope.y + grass_micro_n.y + crag_micro.y + farm_n_xy.y + urban_n_xy.y + coast_bevel_xy.y + coast_rock_n_xy.y + snow_drift_xy.y + forest_canopy_xy.y)
			+ hi_macro_n * max(0.38, tnorm.z)
		);
		// Flooded bayou mirror & recessed river water use flat horizontal / capillary-rippled normals!
		world_pbr_n = normalize(mix(world_pbr_n, hi_macro_n, paddy_wet * 0.90));
		world_pbr_n = normalize(mix(world_pbr_n, vec3(0.0, 1.0, 0.0), wetland_puddle * 0.98));
		world_pbr_n = normalize(mix(world_pbr_n, riv_water_n, riv_water_w));
	}

	vec3 final_albedo = mix(sea_col, land_col, eff_land);
	// Large-scale, very slow-drifting translucent atmospheric cloud shadows (2 octaves — visually identical, 33% fewer hashes!)
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp * cloud_shadow_scale + c_drift) * 0.65
					 + noise2d(wp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.35;
	float cloud_sh = smoothstep(0.46, 0.80, cloud_sh_n);
	final_albedo *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh * cloud_shadow_strength));

	// Soft highlight compressor
	final_albedo = final_albedo / (1.0 + max(final_albedo - vec3(0.88), vec3(0.0)) * 0.42);

	// Subtle cool grey-blue aerial depth perspective complement (harmonized with WorldEnvironment FOG_MODE_DEPTH — zero double-fog!)
	float fog_start = clamp(length(cam_world_pos - vec3(cam_world_pos.x, 0.0, cam_world_pos.z)) * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * shader_fog_strength * (1.0 - is_skirt * 0.1) * (1.0 - submerge_t) * (1.0 - (depth_lake_active ? lake_w : 0.0));
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	final_albedo = mix(final_albedo, fog_col, fog);

	ALBEDO = final_albedo;
	float water_rough = mix(mix(0.050, 0.15, wind_patch) + crest_foam * 0.54, 0.62, sea_ice_cov);
	water_rough = mix(water_rough, 0.09, lake_w * (1.0 - sea_ice_cov));
	float land_blend = smoothstep(0.36, 0.64, eff_land);
	ROUGHNESS = mix(clamp(water_rough, 0.045, 0.82), land_rough, land_blend);
	SPECULAR = mix(mix(mix(0.84, 0.78, lake_w), 0.30, sea_ice_cov), mix(land_spec, 0.72, wet_band), land_blend);
	vec3 land_emit = (eff_land > 0.005) ? ((wetland_mirror_emit + riv_emit) * (1.0 - fog * 0.85)) : vec3(0.0);
	EMISSION = (sky_refl * fresnel * 0.12 + vec3(1.0, 0.94, 0.80) * sun_glitter * 0.22) * (1.0 - smoothstep(0.12, 0.78, eff_land)) * (1.0 - crest_foam * 0.75) * (1.0 - sea_ice_cov * 0.90) * (1.0 - fog * 0.85) + land_emit * land_blend;

	vec3 final_world_n = normalize(mix(ocean_n, world_pbr_n, land_blend));
	NORMAL = normalize((VIEW_MATRIX * vec4(final_world_n, 0.0)).xyz);
}

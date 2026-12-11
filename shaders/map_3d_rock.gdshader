shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

// World-Space Triplanar CC0 PBR Shader for 3D Sculpted Mountain Crags, Cliff Slabs & Talus Boulders.
// Shares the exact same 4K CC0 PBR Atlas (Rock051 / Ground068 / Desert Sandstone) & snowline climate model
// as map_3d_terrain.gdshader so 3D rock outcrops grow seamlessly out of the mountain relief with ZERO pasted look!

uniform sampler2D terrain_albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D terrain_normal_tex : hint_normal, filter_linear_mipmap, repeat_disable;
uniform sampler2D terrain_ormh_tex : filter_linear_mipmap, repeat_disable;
uniform sampler2D terrain_detail_normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D biomes_b_tex : hint_default_black, repeat_enable, filter_linear;

uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float time_sec = 0.0;
uniform float water_level = -0.22;
uniform float has_pbr_atlas = 1.0;
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;

// --- P1/P2 Tunable Coastal Wet-Rock Waterline Band, Cloud Shadows & Depth Fog ---
uniform float wet_rock_height : hint_range(0.05, 0.45) = 0.22;
uniform float wet_rock_darkness : hint_range(0.15, 0.90) = 0.56;
uniform float wet_rock_roughness : hint_range(0.14, 0.42) = 0.23;
uniform float wet_rock_noise : hint_range(0.0, 0.16) = 0.065;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying float v_local_y;
varying float v_inst_seed;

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

vec2 atlas_uv(int slot, vec2 local_uv) {
	float col = float(slot % 4);
	float row = float(slot / 4);
	vec2 inner = vec2(0.0625) + fract(local_uv) * 0.875;
	return vec2((col + inner.x) * 0.25, (row + inner.y) * 0.5);
}

void vertex() {
	vec3 inst_origin = MODEL_MATRIX[3].xyz;
	float h1 = hash21(floor(inst_origin.xz * 4.0));
	v_inst_seed = h1;
	v_local_y = VERTEX.y;

	// Smooth per-instance distance LOD scale fade inside chunk visibility_range_end (76 - 8 = 68)
	float cam_d = length(inst_origin - cam_world_pos);
	float fade_d = cam_d + (h1 - 0.5) * 12.0;
	float lod_sc = 1.0 - smoothstep(48.0, 72.0, fade_d);
	vec3 vpos = VERTEX * lod_sc;
	VERTEX = vpos;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 wp = v_world_pos;
	vec3 wn = normalize(v_world_n);
	vec3 L = normalize(sun_dir);
	vec3 V = normalize(cam_world_pos - wp);

	vec2 map_uv = vec2(fract(wp.x / world_base_w), clamp((wp.z - world_base_y) / world_base_h, 0.001, 0.999));
	vec4 bb = texture(biomes_b_tex, map_uv);
	float w_desert = bb.b;
	float w_snow_biome = bb.g;
	float w_tundra = bb.a;
	float elev_approx = pow(clamp(wp.y / 4.4, 0.0, 1.0), 0.83);

	// True world-space triplanar projection of CC0 Rock051 (slot 4) with seamless XY/ZY/XZ blend
	vec3 tri_w = pow(abs(wn), vec3(4.5));
	tri_w /= max(tri_w.x + tri_w.y + tri_w.z, 1e-4);

	float rock_scale = 0.58;
	vec2 uv_x = wp.zy * rock_scale;
	vec2 uv_y = wp.xz * rock_scale;
	vec2 uv_z = wp.xy * rock_scale;

	vec3 alb = vec3(0.22, 0.21, 0.19);
	float rough = 0.88;
	float ao_tex = 1.0;
	float rock_h = 0.5;
	vec3 rock_n = wn;

	if (has_pbr_atlas > 0.5) {
		vec3 ax = texture(terrain_albedo_tex, atlas_uv(4, uv_x)).rgb;
		vec3 ay = texture(terrain_albedo_tex, atlas_uv(4, uv_y)).rgb;
		vec3 az = texture(terrain_albedo_tex, atlas_uv(4, uv_z)).rgb;
		alb = ax * tri_w.x + ay * tri_w.y + az * tri_w.z;

		vec3 ox = texture(terrain_ormh_tex, atlas_uv(4, uv_x)).rgb;
		vec3 oy = texture(terrain_ormh_tex, atlas_uv(4, uv_y)).rgb;
		vec3 oz = texture(terrain_ormh_tex, atlas_uv(4, uv_z)).rgb;
		vec3 ormh = ox * tri_w.x + oy * tri_w.y + oz * tri_w.z;
		ao_tex = mix(0.60, 1.0, ormh.r);
		rough = clamp(ormh.g * 0.96, 0.72, 0.96);
		rock_h = ormh.b;

		vec3 nx_t = texture(terrain_normal_tex, atlas_uv(4, uv_x)).rgb * 2.0 - 1.0;
		vec3 ny_t = texture(terrain_normal_tex, atlas_uv(4, uv_y)).rgb * 2.0 - 1.0;
		vec3 nz_t = texture(terrain_normal_tex, atlas_uv(4, uv_z)).rgb * 2.0 - 1.0;
		vec3 det_n = texture(terrain_detail_normal_tex, wp.xz * 2.4 + vec2(wp.y * 1.5, -wp.y * 0.9)).rgb * 2.0 - 1.0;

		vec3 wx_n = normalize(vec3(wn.x, wn.y + nx_t.y * 1.10, wn.z + nx_t.x * 1.10));
		vec3 wy_n = normalize(vec3(wn.x + ny_t.x * 1.05, wn.y, wn.z + ny_t.y * 1.05));
		vec3 wz_n = normalize(vec3(wn.x + nz_t.x * 1.10, wn.y + nz_t.y * 1.10, wn.z));
		rock_n = normalize(wx_n * tri_w.x + wy_n * tri_w.y + wz_n * tri_w.z + vec3(det_n.x, 0.0, det_n.y) * 0.44);
	}

	// Sedimentary strata bands & weathering variation matching terrain cliff projection
	float strata = sin(wp.y * 11.5 + noise2d(wp.xz * 1.4) * 3.8) * 0.5 + 0.5;
	float macro_v = noise2d(wp.xz * 0.55 + vec2(wp.y * 0.4, 2.7));
	alb *= mix(0.74, 1.14, strata * 0.46 + macro_v * 0.54);

	// Regional geological coloration: deep weathered alpine granite-slate vs arid ochre sandstone vs dark Nordic basalt
	vec3 granite_tint = vec3(0.92, 0.88, 0.83);
	vec3 desert_sandstone = vec3(1.42, 1.08, 0.70);
	vec3 nordic_basalt = vec3(0.70, 0.74, 0.80);
	vec3 geo_tint = mix(granite_tint, desert_sandstone, smoothstep(0.18, 0.65, w_desert));
	geo_tint = mix(geo_tint, nordic_basalt, smoothstep(0.25, 0.75, w_tundra) * 0.65);
	alb *= geo_tint * (0.86 + 0.22 * v_inst_seed);

	// Subtle mossy lichen on gentle low-elevation foothill rock ledges (kept subtle so grey alpine granite crags stay pure!)
	float moss_zone = smoothstep(0.58, 0.88, rock_n.y) * (1.0 - smoothstep(0.10, 0.24, elev_approx)) * (1.0 - smoothstep(0.15, 0.50, w_desert));
	float moss_patch = moss_zone * smoothstep(0.36, 0.78, noise2d(wp.xz * 2.4 + vec2(4.1, 1.7)));
	alb = mix(alb, vec3(0.11, 0.145, 0.055), moss_patch * 0.34);

	// Glossy wave-splashed dark wet rock band 1-2m above sea level (Roughness 0.20-0.30, height-noise broken!) + submerged olive kelp crust!
	float tide_w = ((noise2d(wp.xz * 6.5 + vec2(3.1, 8.4)) - 0.5) * 0.62 + (noise2d(wp.xz * 18.0 - vec2(4.7, 2.1)) - 0.5) * 0.38) * wet_rock_noise * 2.0;
	float wet_tide = 1.0 - smoothstep(water_level + 0.01, water_level + wet_rock_height + tide_w, wp.y);
	float underwater_rock = 1.0 - smoothstep(water_level - 0.06, water_level + 0.02, wp.y);
	if (wet_tide > 0.01) {
		alb *= mix(1.0, clamp(1.0 - wet_rock_darkness, 0.18, 0.85), wet_tide * 0.94);
		rough = mix(rough, wet_rock_roughness, wet_tide * (1.0 - underwater_rock * 0.40) * 0.94);
		if (underwater_rock > 0.01) {
			float kelp_n = noise2d(wp.xz * 4.8 + vec2(3.1, 7.2));
			alb = mix(alb, vec3(0.055, 0.082, 0.044), underwater_rock * smoothstep(0.35, 0.78, kelp_n) * 0.45);
		}
	}

	// Base grounding contact AO where rock merges into terrain slope
	float base_ao = mix(0.62, 1.04, smoothstep(-0.18, 0.24, v_local_y));
	alb *= base_ao * ao_tex;

	// Exact latitude-matched climate + summer alpine glacier + winter snow cover (NO summer snow on low Beijing/Mediterranean hills!)
	float real_lat = 79.453125 * (1.0 - 2.0 * map_uv.y) + 10.0;
	float abs_lat = abs(real_lat);
	float lon = -180.0 + 360.0 * map_uv.x;
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	// Convert world_y back to approximate normalized DEM elev (inverse of (0.30e + 0.70e^1.32)*4.4)
	float e_dem = pow(clamp(wp.y / 4.4, 0.0, 1.0), 0.83);
	float clim_shift = climate_snow_lat_shift(lon, real_lat, e_dem, hemi_w);
	float lat_start = mix(66.0, 41.5, hemi_w) + clim_shift;
	float dry_gate = 1.0 - smoothstep(0.26, 0.72, w_desert) * 0.80;
	float winter_lat = smoothstep(lat_start, lat_start + 10.0, abs_lat + (macro_v - 0.5) * 6.5) * hemi_w * dry_gate;
	// Match exact latitude-calibrated terrain snowline (Alps > 0.385 stay glaciated; Beijing 0.448 at 40N & Appalachians < 40N stay snow-free!)
	float alpine_lat_t = smoothstep(42.5, 47.0, abs_lat);
	float winter_subtrop_gate = smoothstep(37.5, 46.5, abs_lat);
	float alt_snow_thresh = mix(0.765, 0.365, alpine_lat_t) - hemi_w * 0.18 * winter_subtrop_gate;
	float alpine_snow = smoothstep(alt_snow_thresh, alt_snow_thresh + 0.078, e_dem + (macro_v - 0.5) * 0.040) * mix(0.45, 1.0, dry_gate);
	float snow_cov = clamp(max(max(winter_lat, alpine_snow), w_snow_biome * 0.88 * smoothstep(0.35, 0.47, e_dem + step(58.0, abs_lat) * 0.25)), 0.0, 1.0);
	// Crevice-soft natural snow dusting on upper ledges (blends smoothly with rock height map, NEVER flat white triangles!)
	float ledge_snow = smoothstep(0.36, 0.78, rock_n.y + (macro_v - 0.5) * 0.22 - (rock_h - 0.5) * 0.30) * snow_cov;
	if (ledge_snow > 0.02) {
		vec3 snow_col = mix(vec3(0.56, 0.68, 0.84), vec3(0.84, 0.88, 0.94), clamp(max(dot(rock_n, L), 0.0) * 0.65 + 0.35, 0.0, 1.0));
		alb = mix(alb, snow_col, ledge_snow * 0.88);
		rough = mix(rough, 0.64, ledge_snow);
	}

	// Match large-scale slow drifting atmospheric cloud shadows (10-15% max darkening) 1:1 with terrain!
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(wp.xz * cloud_shadow_scale + c_drift) * 0.58
					 + noise2d(wp.xz * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.28
					 + noise2d(wp.xz * (cloud_shadow_scale * 0.45) + c_drift * 0.65 - vec2(4.2, 8.1)) * 0.14;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	alb *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength));

	// Atmospheric horizon perspective matching terrain shader 1:1 (skip fog on submerged reef rocks — OceanWater adds fog above!)
	float dist = length(wp - cam_world_pos);
	float fog_start = clamp(cam_world_pos.y * 1.48, 26.0, 520.0);
	float fog = smoothstep(fog_start, fog_start * 3.8, dist) * shader_fog_strength * (1.0 - underwater_rock);
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	vec3 fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	alb = mix(alb, fog_col, fog);

	ALBEDO = alb;
	METALLIC = 0.0;
	ROUGHNESS = rough;
	SPECULAR = mix(mix(0.24, 0.42, ledge_snow), 0.62, wet_tide * (1.0 - underwater_rock * 0.6));
	AO = base_ao * ao_tex;
	AO_LIGHT_AFFECT = 0.45;
	NORMAL = normalize((VIEW_MATRIX * vec4(rock_n, 0.0)).xyz);
}

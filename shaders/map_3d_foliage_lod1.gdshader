shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

// Ultra-Lean Opaque Mid-Ground Canopy Grove Shader (Victoria 3 Mid-Zoom Alignment):
// - Zero alpha-scissor discard, zero fragment texture fetches, zero fragment noise -> full Early-Z speed!
// - Appears smoothly right as 3D terrain finishes fading in (zoom ~5.2..8 -> cam_d 290..175u)
//   as miniature Victoria 3 trees, and cross-scales seamlessly into LOD0 botanical trees (cam_d 66..44u).
// - Exact 1:1 color, climate, humid bayou emerald, autumn russet, winter snow, cloud shadow & fog match with map_3d_foliage.gdshader!

uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;
uniform float linearize_vertex_color = 0.0;

uniform float foliage_albedo_darken : hint_range(0.45, 1.25) = 0.98;
uniform float foliage_olive_shift : hint_range(0.0, 1.00) = 0.38;
uniform float foliage_autumn_russet : hint_range(0.0, 1.00) = 0.54;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_col;
varying vec3 v_world_n;
varying float v_crown_ao;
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

void vertex() {
	vec3 inst_origin = MODEL_MATRIX[3].xyz;
	float h1 = hash21(floor(inst_origin.xz * 7.5));
	float cam_d = length(inst_origin - cam_world_pos);

	// Smooth organic distance envelope:
	// - Far fade-in: miniature trees already appear cleanly across mid-ground (cam_d 295 -> 185, zoom ~5.4..8.5)
	// - Mid-ground miniature scale: subtly smaller (~0.74x) at distant mid-zoom like Victoria 3, growing to ~1.18x near handoff
	// - Near fade-out: shrinks cleanly out across cam_d 66 -> 44 while LOD0 grows in across 82 -> 56 (zero bald gap!)
	float fade_far_d = cam_d + (h1 - 0.5) * 32.0;
	float far_in = 1.0 - smoothstep(185.0, 295.0, fade_far_d);
	float fade_near_d = cam_d + (h1 - 0.5) * 14.0;
	float near_out = smoothstep(40.0, 60.0, fade_near_d);
	float lod_mask = far_in * near_out;

	if (lod_mask <= 0.004) {
		VERTEX = vec3(0.0);
		v_col = vec3(0.0);
		v_world_n = vec3(0.0, 1.0, 0.0);
		v_crown_ao = 1.0;
		v_fog = 0.0;
		v_fog_col = vec3(0.6);
	} else {
	// Victoria 3 mid-ground scale: cohesive miniature groves at mid-zoom, fuller overlapping canopy near LOD0 handoff
	float mid_scale_xz = mix(1.36, 1.04, smoothstep(75.0, 235.0, cam_d));
	float mid_scale_y = mix(1.18, 0.84, smoothstep(75.0, 235.0, cam_d));
	float final_sc_y = lod_mask * mid_scale_y;
	vec3 vpos = vec3(VERTEX.x * lod_mask * mid_scale_xz, VERTEX.y * final_sc_y, VERTEX.z * lod_mask * mid_scale_xz);
	// Subtle vertical lift keeps miniature mid-ground crowns crisply proud of slightly coarser TerrainCore relief
	vpos.y += smoothstep(120.0, 240.0, cam_d) * 0.025 * lod_mask;
	VERTEX = vpos;

	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn_raw = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// Match LOD0's skyward-tilted spherical crown normal so miniature cones/domes catch warm sun without harsh dark sides
	vec3 wn = normalize(mix(wn_raw, vec3(wn_raw.x, max(wn_raw.y, 0.34), wn_raw.z), 0.58));
	v_world_n = wn;

	// Compute all climate, palette, snow, cloud shadow & fog once per vertex (zero per-pixel ALU waste!)
	float h2 = hash21(floor(inst_origin.xz * 7.5) + vec2(37.0, 91.0));
	float h3 = hash21(floor(inst_origin.xz * 2.2) + vec2(11.0, 53.0));
	float uv_y = clamp((inst_origin.z - world_base_y) / world_base_h, 0.0, 1.0);
	float uv_x = fract(inst_origin.x / world_base_w);
	float real_lat = 79.453125 * (1.0 - 2.0 * uv_y) + 10.0;
	float lon = -180.0 + 360.0 * uv_x;
	float us_humid = smoothstep(-97.0, -91.0, lon) * (1.0 - smoothstep(-76.0, -70.0, lon))
				   * smoothstep(23.0, 29.0, real_lat) * (1.0 - smoothstep(38.0, 44.0, real_lat));

	vec3 deep_spruce = mix(vec3(0.36, 0.40, 0.32), vec3(0.30, 0.37, 0.30), us_humid);
	vec3 rich_olive = mix(vec3(0.46, 0.46, 0.34), vec3(0.38, 0.42, 0.34), us_humid);
	vec3 burnt_russet = vec3(0.76, 0.48, 0.28);
	vec3 warm_amber = vec3(0.80, 0.58, 0.34);
	float autumn_patch = noise2d(inst_origin.xz * 0.55 + vec2(7.3, 14.1)) * 0.62 + h2 * 0.38;
	float russet_w = smoothstep(0.58, 0.85, autumn_patch) * foliage_autumn_russet * (1.0 - us_humid * 0.85);
	vec3 tint = mix(deep_spruce, rich_olive, h1);
	tint = mix(tint, mix(burnt_russet, warm_amber, h3), russet_w * 0.68);
	float t_lum = dot(tint, vec3(0.299, 0.587, 0.114));
	tint = mix(tint, vec3(t_lum * 0.98, t_lum * 1.00, t_lum * 0.84), foliage_olive_shift * 0.36 * (1.0 - russet_w * 0.60));
	tint *= (0.82 + 0.30 * h3) * foliage_albedo_darken;

	float dry_med = smoothstep(45.0, 35.0, abs(real_lat)) * smoothstep(-10.0, 0.0, lon) * (1.0 - smoothstep(34.0, 44.0, lon));
	float dry_nc = smoothstep(100.0, 110.0, lon) * (1.0 - smoothstep(120.0, 128.0, lon)) * smoothstep(32.0, 37.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat));
	float warm_wood = clamp(max(dry_med, dry_nc), 0.0, 1.0);
	vec3 inst_tint = mix(tint, tint * vec3(1.14, 1.04, 0.80), warm_wood * 0.50);

	// Calm painterly Victoria 3 sage-spruce mid-ground reflectance harmonized 1:1 with LOD0 & terrain!
	vec3 raw_c = COLOR.rgb;
	vec3 base = (linearize_vertex_color > 0.5) ? pow(max(raw_c, vec3(0.0)), vec3(2.2)) : raw_c;
	vec3 atlas_ref = (COLOR.a < 0.35) ? vec3(0.044, 0.056, 0.036) : vec3(0.054, 0.062, 0.038);
	vec3 col = atlas_ref * mix(vec3(0.90), mix(vec3(0.86), base * 1.48, 0.46) * inst_tint, 0.46);
	float cl_lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(cl_lum * 0.99, cl_lum * 1.01, cl_lum * 0.90), 0.32);
	float cg_ex = max(col.g - max(col.r, col.b), 0.0);
	col.g -= cg_ex * 0.42;
	col.r += cg_ex * 0.18;
	col.b += cg_ex * 0.24;

	// Soft canopy AO + sky hemisphere tint matching LOD0 without darkening tiny mid-ground silhouettes into dark specks
	float local_y = VERTEX.y / max(final_sc_y, 0.01);
	float crown_ao = mix(0.64, 1.08, smoothstep(-0.02, 0.24, local_y));
	float sky_hemi = clamp(wn.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 top_hemi_col = mix(vec3(1.04, 0.99, 0.88), vec3(0.94, 0.98, 0.88), us_humid);
	col *= crown_ao * mix(vec3(0.74, 0.82, 0.90), top_hemi_col, sky_hemi);
	v_crown_ao = mix(0.80, 1.0, smoothstep(-0.02, 0.24, local_y));

	vec3 L = normalize(sun_dir);
	vec3 V = normalize(cam_world_pos - world_pos);
	float sun_top = max(dot(wn, L), 0.0);

	// Slow drifting cloud shadow (2 octaves in vertex!)
	vec2 fwp = inst_origin.xz;
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(fwp * cloud_shadow_scale + c_drift) * 0.65
					 + noise2d(fwp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.35;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	col *= (vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength));

	// Per-grove physically grounded winter & alpine snow cover (matches LOD0 & terrain 1:1!)
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	float elev_approx = pow(clamp(inst_origin.y / 4.4, 0.0, 1.0), 0.83);
	float clim_shift = climate_snow_lat_shift(lon, real_lat, elev_approx, hemi_w);
	float lat_start = mix(66.0, 44.5, hemi_w) + clim_shift;
	float alpine_lat_t = smoothstep(42.5, 46.5, abs(real_lat));
	float alt_thresh = mix(0.695, 0.395, alpine_lat_t) - hemi_w * 0.18 * smoothstep(37.5, 46.5, abs(real_lat));
	float alt_cold = smoothstep(alt_thresh, alt_thresh + 0.085, elev_approx);
	float winter_snow = clamp(max(smoothstep(lat_start, lat_start + 10.0, abs(real_lat) + (h3 - 0.5) * 6.5) * hemi_w, alt_cold * 0.85), 0.0, 1.0);
	if (winter_snow > 0.03) {
		float snow_cap = smoothstep(-0.08, 0.52, wn.y) * smoothstep(0.04, 0.22, local_y);
		float canopy_snow = clamp(winter_snow * mix(0.28, 0.94, snow_cap), 0.0, 0.92);
		vec3 snow_tree_col = mix(vec3(0.50, 0.62, 0.78), vec3(0.86, 0.90, 0.95), clamp(sun_top * 0.60 + sky_hemi * 0.40, 0.0, 1.0));
		col = mix(col * mix(vec3(1.0), vec3(0.76, 0.84, 0.96), winter_snow * 0.50), snow_tree_col, canopy_snow);
	} else {
		col += col * vec3(0.14, 0.12, 0.06) * (sun_top * 0.07);
	}

	// Aerial depth perspective fog matching terrain 1:1
	float fog_start = clamp(cam_world_pos.y * 1.48, 26.0, 520.0);
	v_fog = smoothstep(fog_start, fog_start * 3.8, cam_d) * shader_fog_strength;
	float sun_scatter = pow(max(dot(-V, L), 0.0), 4.0);
	v_fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter * 0.42);
	v_col = col;
	}
}

void fragment() {
	ALBEDO = mix(v_col, v_fog_col, v_fog);
	METALLIC = 0.0;
	ROUGHNESS = 0.84;
	SPECULAR = 0.12;
	AO = v_crown_ao;
	AO_LIGHT_AFFECT = 0.35;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(v_world_n), 0.0)).xyz);
}

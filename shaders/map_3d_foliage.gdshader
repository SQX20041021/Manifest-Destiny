shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

// AAA Victoria 3 Alpha-Cutout Botanical Foliage & Forked-Branch Shader:
// - COLOR.a > 0.5: Solid 3D woody trunks & diverging forked limbs (树杈) with vertical bark grain
// - COLOR.a <= 0.5: Alpha-scissor botanical leaf-spray cards with real leaf gaps (叶间隙),
//   normal-mapped leaf clusters, bent spherical canopy lighting, warm SSS & dappled leaf shadows!

uniform sampler2D foliage_albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D foliage_normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float has_foliage_atlas = 0.0;

uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float time_sec = 0.0;
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;
uniform float linearize_vertex_color = 0.0;

// --- P2 Deep Olive & Humid Emerald Woodland Palette, Slow Cloud Shadows & Depth Fog Controls ---
uniform float foliage_albedo_darken : hint_range(0.45, 1.25) = 0.98;
uniform float foliage_olive_shift : hint_range(0.0, 1.00) = 0.38;
uniform float foliage_autumn_russet : hint_range(0.0, 1.00) = 0.54;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.35) = 0.07;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying float v_local_y;
varying vec3 v_inst_tint;
varying float v_winter_snow;
varying float v_is_card;
varying float v_us_humid;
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

void vertex() {
	vec3 inst_origin = MODEL_MATRIX[3].xyz;
	float h1 = hash21(floor(inst_origin.xz * 7.5));
	float cam_d = length(inst_origin - cam_world_pos);
	// Organic per-cluster LOD0 fade-out (52..74u, +-7u jitter -> all 0 by 81u, strictly inside chunk visibility_range_end=104u!)
	// Overlaps cleanly with LOD1 mid-ground grove fade-in (40..60u) for 100% seamless Vic3 continuity!
	float fade_d = cam_d + (h1 - 0.5) * 14.0;
	float tree_lod_scale = 1.0 - smoothstep(52.0, 74.0, fade_d);
	if (tree_lod_scale <= 0.004) {
		VERTEX = vec3(0.0);
		v_world_pos = inst_origin;
		v_world_n = vec3(0.0, 1.0, 0.0);
		v_local_y = 0.0;
		v_inst_tint = vec3(0.5);
		v_winter_snow = 0.0;
		v_is_card = 0.0;
		v_us_humid = 0.0;
		v_cloud_mul = vec3(1.0);
		v_fog = 0.0;
		v_fog_col = vec3(0.6);
	} else {
	float h2 = hash21(floor(inst_origin.xz * 7.5) + vec2(37.0, 91.0));
	float h3 = hash21(floor(inst_origin.xz * 2.2) + vec2(11.0, 53.0));

	// Compute geographic climate early so humid southern bayou woods (Mississippi!) stay lush verdant emerald-olive
	// while East Asian / Mediterranean hills blend warm olive + clustered autumn russet!
	float uv_y = clamp((inst_origin.z - world_base_y) / world_base_h, 0.0, 1.0);
	float uv_x = fract(inst_origin.x / world_base_w);
	float real_lat = 79.453125 * (1.0 - 2.0 * uv_y) + 10.0;
	float lon = -180.0 + 360.0 * uv_x;
	float us_humid_wood = smoothstep(-97.0, -91.0, lon) * (1.0 - smoothstep(-76.0, -70.0, lon)) * smoothstep(23.0, 29.0, real_lat) * (1.0 - smoothstep(38.0, 44.0, real_lat));
	v_us_humid = us_humid_wood;

	// Calm painterly Victoria 3 woodland palette: dark dusty spruce & muted olive harmonized seamlessly into terrain
	vec3 deep_spruce = mix(vec3(0.36, 0.40, 0.32), vec3(0.30, 0.37, 0.30), us_humid_wood);
	vec3 rich_olive = mix(vec3(0.46, 0.46, 0.34), vec3(0.38, 0.42, 0.34), us_humid_wood);
	vec3 burnt_russet = vec3(0.76, 0.48, 0.28);
	vec3 warm_amber = vec3(0.80, 0.58, 0.34);
	float autumn_patch = noise2d(inst_origin.xz * 0.55 + vec2(7.3, 14.1)) * 0.62 + h2 * 0.38;
	float russet_w = smoothstep(0.58, 0.85, autumn_patch) * foliage_autumn_russet * (1.0 - us_humid_wood * 0.85);
	vec3 tint = mix(deep_spruce, rich_olive, h1);
	tint = mix(tint, mix(burnt_russet, warm_amber, h3), russet_w * 0.68);
	float t_lum = dot(tint, vec3(0.299, 0.587, 0.114));
	tint = mix(tint, vec3(t_lum * 0.98, t_lum * 1.00, t_lum * 0.84), foliage_olive_shift * 0.36 * (1.0 - russet_w * 0.60));
	tint *= (0.82 + 0.30 * h3) * foliage_albedo_darken;
	v_local_y = VERTEX.y;
	v_is_card = (COLOR.a < 0.5) ? 1.0 : 0.0;

	// Gentle living wind sway + subtle leaf flutter
	float sway_mask = smoothstep(0.04, 0.32, VERTEX.y);
	float ph = time_sec * 1.60 + inst_origin.x * 1.3 + inst_origin.z * 1.1 + h1 * 6.28318;
	vec3 vpos = VERTEX * tree_lod_scale;
	float flutter = v_is_card * sin(time_sec * 3.1 + VERTEX.x * 18.0 + inst_origin.x * 4.0) * 0.006;
	vpos.x += (sin(ph) * 0.018 + flutter) * sway_mask * tree_lod_scale;
	vpos.z += (cos(ph * 0.83 + 1.1) * 0.014 - flutter) * sway_mask * tree_lod_scale;
	VERTEX = vpos;

	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);

	// Hoist low-frequency drifting cloud shadow & aerial depth fog to vertex (identical visuals, zero per-pixel noise!)
	vec2 fwp = inst_origin.xz;
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(fwp * cloud_shadow_scale + c_drift) * 0.65
					 + noise2d(fwp * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.35;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	v_cloud_mul = vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength);
	float fog_start = clamp(cam_world_pos.y * 1.48, 26.0, 520.0);
	v_fog = smoothstep(fog_start, fog_start * 3.8, cam_d) * shader_fog_strength;
	vec3 V_v = normalize(cam_world_pos - inst_origin);
	float sun_scatter_v = pow(max(dot(-V_v, normalize(sun_dir)), 0.0), 4.0);
	v_fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter_v * 0.42);

	// Per-tree physically-grounded altitude + monsoon + maritime winter snow cover (matches terrain shader 1:1!)
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	float elev_approx = pow(clamp(inst_origin.y / 4.4, 0.0, 1.0), 0.83);
	float clim_shift = climate_snow_lat_shift(lon, real_lat, elev_approx, hemi_w);
	float lat_start = mix(66.0, 44.5, hemi_w) + clim_shift;
	float alpine_lat_t = smoothstep(42.5, 46.5, abs(real_lat));
	float alt_thresh = mix(0.695, 0.395, alpine_lat_t) - hemi_w * 0.18 * smoothstep(37.5, 46.5, abs(real_lat));
	float alt_cold = smoothstep(alt_thresh, alt_thresh + 0.085, elev_approx);
	float edge_jitter = (h3 - 0.5) * 6.5;
	v_winter_snow = clamp(max(smoothstep(lat_start, lat_start + 10.0, abs(real_lat) + edge_jitter) * hemi_w, alt_cold * 0.85), 0.0, 1.0);

	// Regional climate harmony: warm olive-cypress in Mediterranean & North China, lush jade-olive in Jiangnan/Shanghai!
	float dry_med = smoothstep(45.0, 35.0, abs(real_lat)) * smoothstep(-10.0, 0.0, lon) * (1.0 - smoothstep(34.0, 44.0, lon));
	float dry_nc = smoothstep(100.0, 110.0, lon) * (1.0 - smoothstep(120.0, 128.0, lon)) * smoothstep(32.0, 37.0, real_lat) * (1.0 - smoothstep(43.0, 48.0, real_lat));
	float warm_wood = clamp(max(dry_med, dry_nc), 0.0, 1.0);
	v_inst_tint = mix(tint, tint * vec3(1.14, 1.04, 0.80), warm_wood * 0.50);
	}
}

void fragment() {
	vec3 raw_c = COLOR.rgb;
	vec3 base = (linearize_vertex_color > 0.5) ? pow(max(raw_c, vec3(0.0)), vec3(2.2)) : raw_c;
	vec3 wn = normalize(v_world_n);
	vec3 L = normalize(sun_dir);
	vec3 V = normalize(cam_world_pos - v_world_pos);
	float frag_d = length(v_world_pos - cam_world_pos);

	bool is_card = (v_is_card > 0.5) && (has_foliage_atlas > 0.5);
	float alpha_out = 1.0;
	vec3 col = base;
	float is_foliage = 0.0;
	vec3 leaf_n = wn;

	if (is_card) {
		vec4 tex_c = texture(foliage_albedo_tex, UV);
		// Distance-preserving alpha coverage boost prevents mipmap thinning while keeping razor-crisp close-up leaf gaps!
		float mip_boost = mix(1.0, 1.45, smoothstep(14.0, 52.0, frag_d));
		alpha_out = clamp(tex_c.a * mip_boost, 0.0, 1.0);
		if (alpha_out < 0.45) {
			discard;
		}
		// Distinguish fine dark brown twigs drawn inside the card vs muted moss/olive leaves
		is_foliage = smoothstep(0.015, 0.10, tex_c.g - tex_c.r * 0.88);
		// Keep painted botanical leaf cards calm, desaturated sage-spruce matching Vic3 terrain harmony!
		vec3 tinted_leaf = tex_c.rgb * mix(vec3(0.86), mix(vec3(0.84), base * 1.48, 0.46) * v_inst_tint, is_foliage);
		float lf_lum = dot(tinted_leaf, vec3(0.299, 0.587, 0.114));
		vec3 calm_leaf = mix(tinted_leaf, vec3(lf_lum * 0.99, lf_lum * 1.01, lf_lum * 0.90), 0.36 * is_foliage);
		float lg_ex = max(calm_leaf.g - max(calm_leaf.r, calm_leaf.b), 0.0) * is_foliage;
		calm_leaf.g -= lg_ex * 0.44;
		calm_leaf.r += lg_ex * 0.19;
		calm_leaf.b += lg_ex * 0.25;
		col = calm_leaf;

		// Perturb bent volumetric canopy normal with leaf-card tangent normal map
		vec3 fn_ts = texture(foliage_normal_tex, UV).rgb * 2.0 - 1.0;
		// Keep double-sided card lighting warm and cohesive (never pitch-black backfaces!)
		vec3 hemi_n = normalize(mix(wn, vec3(wn.x, max(wn.y, 0.25), wn.z), 0.55));
		vec3 side_t = normalize(cross(vec3(0.0, 1.0, 0.0), hemi_n) + vec3(1e-4, 0.0, 0.0));
		vec3 side_b = normalize(cross(hemi_n, side_t));
		leaf_n = normalize(hemi_n + (side_t * fn_ts.x + side_b * fn_ts.y) * (0.48 * is_foliage));
	} else {
		// Solid 3D woody trunk & diverging forked limbs (树杈) with lightweight procedural bark grain
		float bark_g = 0.5 + 0.5 * sin((v_world_pos.x + v_world_pos.z) * 120.0 + sin(v_local_y * 42.0) * 1.6);
		col = base * (0.78 + 0.30 * bark_g);
		leaf_n = wn;
	}

	// Grounded root AO -> deep shaded forest canopy base -> sunlit emerald/olive crown tips + cool sky-blue shadow bounce!
	float crown_ao = mix(0.36, 1.06, smoothstep(-0.02, 0.30, v_local_y));
	float sky_hemi = clamp(leaf_n.y * 0.5 + 0.5, 0.0, 1.0);
	vec3 top_hemi_col = mix(vec3(1.04, 0.99, 0.88), vec3(0.94, 0.98, 0.88), v_us_humid);
	col *= crown_ao * mix(vec3(0.68, 0.76, 0.88), top_hemi_col, sky_hemi);

	// Restrained warm golden afternoon leaf-edge translucency harmonizing foliage into terrain lighting
	float sun_top = max(dot(leaf_n, L), 0.0);
	float back_lit = pow(max(dot(V, -L), 0.0), 3.0) * is_foliage * smoothstep(0.05, 0.24, v_local_y);
	col += col * vec3(0.16, 0.14, 0.07) * (back_lit * 0.20 + sun_top * is_foliage * 0.06) * (1.0 - v_winter_snow * 0.85);

	// Apply vertex-evaluated drifting cloud shadows
	col *= v_cloud_mul;

	// Victoria 3 snow-laden winter trees: frosted snow-draped upper leaf boughs + dark spruce undersides!
	if (v_winter_snow > 0.03) {
		float snow_n = 0.5 + 0.5 * sin(v_world_pos.x * 42.0 + v_world_pos.z * 37.0 + v_local_y * 24.0);
		float snow_cap = smoothstep(-0.10, 0.54, leaf_n.y + (snow_n - 0.5) * 0.28) * smoothstep(0.04, 0.22, v_local_y);
		float canopy_snow = clamp(v_winter_snow * mix(0.30, 0.96, snow_cap) * mix(0.18, 1.0, is_foliage), 0.0, 0.94);
		vec3 snow_tree_col = mix(vec3(0.50, 0.62, 0.78), vec3(0.86, 0.90, 0.95), clamp(sun_top * 0.60 + sky_hemi * 0.40, 0.0, 1.0));
		col = mix(col * mix(vec3(1.0), vec3(0.76, 0.84, 0.96), v_winter_snow * 0.50), snow_tree_col, canopy_snow);
	}

	// Seamless cool-blue atmospheric depth perspective matching terrain shader 1:1
	col = mix(col, v_fog_col, v_fog);

	ALBEDO = col;
	ALPHA = alpha_out;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.92, 0.78, is_foliage);
	SPECULAR = mix(0.06, 0.18, is_foliage);
	AO = crown_ao;
	AO_LIGHT_AFFECT = 0.72;
	NORMAL = normalize((VIEW_MATRIX * vec4(leaf_n, 0.0)).xyz);
}

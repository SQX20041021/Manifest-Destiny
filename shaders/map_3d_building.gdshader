shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

#include "res://shaders/climate_common.gdshaderinc"

uniform sampler2D bldg_pbr_albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D bldg_pbr_normal_tex : repeat_enable, filter_linear_mipmap;
uniform float has_bldg_pbr_tex = 0.0;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float season_winter : hint_range(-1.0, 1.0) = 0.0;
uniform float time_sec = 0.0;
uniform float water_level = -0.22;
uniform float world_base_w = 1600.0;
uniform float world_base_h = 706.25;
uniform float world_base_y = 147.0;
uniform float linearize_vertex_color = 0.0;

// --- P1/P2 Tunable Architecture Roof, Glazed Tile Specular, Eave, Cloud Shadow & Depth Fog Controls ---
uniform float roof_albedo_darken : hint_range(0.45, 1.20) = 0.86;
uniform float roof_saturation : hint_range(0.30, 1.20) = 0.88;
uniform float eave_ao_strength : hint_range(0.40, 2.00) = 1.32;
uniform float wall_weathered_darken : hint_range(0.55, 1.15) = 0.90;
uniform float roof_glaze_roughness : hint_range(0.18, 0.75) = 0.34;
uniform float roof_ridge_highlight : hint_range(0.0, 1.50) = 0.82;
uniform float roof_min_albedo : hint_range(0.0, 0.14) = 0.044;
uniform float cloud_shadow_speed : hint_range(0.0, 0.15) = 0.016;
uniform float cloud_shadow_scale : hint_range(0.005, 0.15) = 0.042;
uniform float cloud_shadow_strength : hint_range(0.0, 0.35) = 0.13;
uniform float shader_fog_strength : hint_range(0.0, 0.40) = 0.07;

varying vec3 v_world_pos;
varying vec3 v_world_n;
varying vec3 v_local_pos;
varying vec3 v_local_n;
varying float v_winter_snow;
varying vec3 v_cloud_mul;
varying float v_fog;
varying vec3 v_fog_col;
varying vec2 v_inst_hash;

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

// Sample a tile from the 2x2 CC0 architectural PBR atlas (1024px tiles, exact padded inner [64..960]/1024)
void sample_arch_slot(int slot, vec2 uv, out vec3 alb, out vec3 nrm) {
	float col = float(slot % 2);
	float row = float(slot / 2);
	vec2 f_uv = vec2(0.0625) + fract(uv) * 0.875;
	vec2 a_uv = (vec2(col, row) + f_uv) * 0.5;
	vec2 dx = dFdx(uv) * (0.875 * 1024.0);
	vec2 dy = dFdy(uv) * (0.875 * 1024.0);
	float lod = clamp(0.5 * log2(max(max(dot(dx, dx), dot(dy, dy)), 1.0)), 0.0, 4.0);
	alb = textureLod(bldg_pbr_albedo_tex, a_uv, lod).rgb;
	nrm = textureLod(bldg_pbr_normal_tex, a_uv, lod).rgb * 2.0 - 1.0;
}

void vertex() {
	vec3 inst_origin = MODEL_MATRIX[3].xyz;
	vec2 ih_key = floor(inst_origin.xz * 7.5);
	float bh = hash21(ih_key);
	float bh2 = hash21(ih_key + vec2(37.0, 91.0));
	v_inst_hash = vec2(bh, bh2);

	float b_cam_d = length(inst_origin - cam_world_pos);
	float bldg_lod_scale = 1.0 - smoothstep(140.0, 212.0, b_cam_d + (bh - 0.5) * 16.0);
	v_local_pos = VERTEX;
	v_local_n = normalize(NORMAL);
	VERTEX *= bldg_lod_scale;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);

	float uv_y = clamp((inst_origin.z - world_base_y) / world_base_h, 0.0, 1.0);
	float uv_x = fract(inst_origin.x / world_base_w);
	float real_lat = 79.453125 * (1.0 - 2.0 * uv_y) + 10.0;
	float lon = -180.0 + 360.0 * uv_x;
	float signed_w = (real_lat >= 0.0) ? season_winter : -season_winter;
	float hemi_w = smoothstep(-0.10, 0.86, signed_w);
	float elev_approx = pow(clamp(inst_origin.y / 4.4, 0.0, 1.0), 0.83);
	float clim_shift = climate_snow_lat_shift(lon, real_lat, elev_approx, hemi_w);
	float lat_start = mix(65.0, 41.5, hemi_w) + clim_shift;
	v_winter_snow = clamp(smoothstep(lat_start, lat_start + 10.0, abs(real_lat)) * hemi_w, 0.0, 1.0);

	// Hoist drifting cloud shadows & aerial fog to vertex (identical visuals, zero per-pixel noise!)
	vec2 c_drift = vec2(time_sec * cloud_shadow_speed, -time_sec * cloud_shadow_speed * 0.42);
	float cloud_sh_n = noise2d(inst_origin.xz * cloud_shadow_scale + c_drift) * 0.65
					 + noise2d(inst_origin.xz * (cloud_shadow_scale * 2.15) + c_drift * 1.35 + vec2(11.3, 5.7)) * 0.35;
	float cloud_sh_m = smoothstep(0.46, 0.80, cloud_sh_n);
	v_cloud_mul = vec3(1.0) - vec3(1.12, 1.00, 0.82) * (cloud_sh_m * cloud_shadow_strength);
	float fog_start = clamp(cam_world_pos.y * 1.48, 26.0, 520.0);
	v_fog = smoothstep(fog_start, fog_start * 3.8, b_cam_d) * shader_fog_strength;
	vec3 V_v = normalize(cam_world_pos - inst_origin);
	float sun_scatter_v = pow(max(dot(-V_v, normalize(sun_dir)), 0.0), 4.0);
	v_fog_col = mix(vec3(0.58, 0.69, 0.81), vec3(0.84, 0.79, 0.70), sun_scatter_v * 0.42);
}

void fragment() {
	vec3 raw_c = COLOR.rgb;
	// Forward+ Vulkan expects linear ALBEDO while SurfaceTool vertex colors are authored in sRGB!
	vec3 base = (linearize_vertex_color > 0.5) ? pow(max(raw_c, vec3(0.0)), vec3(2.2)) : raw_c;
	vec3 wn = normalize(v_world_n);
	vec3 ln = normalize(v_local_n);

	// Material classification from authored sRGB vertex palette & local normal:
	float is_roof = smoothstep(0.38, 0.78, abs(ln.y));
	float is_plaza = step(v_local_pos.y, 0.032) * smoothstep(0.72, 0.95, ln.y);
	// Restrict warm emissive glow strictly to vertical window/lantern strips (NEVER glowing Asian golden roofs or golden spires!)
	float warm_glow = smoothstep(0.88, 0.98, raw_c.r) * smoothstep(0.70, 0.90, raw_c.g) * smoothstep(0.34, 0.56, raw_c.b) * (1.0 - is_roof);
	float molten_glow = smoothstep(0.88, 0.99, raw_c.r) * smoothstep(0.32, 0.58, raw_c.g) * (1.0 - smoothstep(0.18, 0.35, raw_c.b)) * (1.0 - is_roof);
	float lantern_glow = smoothstep(0.94, 0.99, raw_c.r) * smoothstep(0.86, 0.96, raw_c.g) * smoothstep(0.46, 0.68, raw_c.b) * (1.0 - is_roof);
	float emissive_mask = clamp(max(warm_glow * 0.48, max(molten_glow * 1.05, lantern_glow * 0.85)), 0.0, 1.1);

	float gold_mask = smoothstep(0.70, 0.88, raw_c.r) * smoothstep(0.50, 0.72, raw_c.g) * (1.0 - smoothstep(0.24, 0.44, raw_c.b)) * (1.0 - molten_glow);
	float copper_mask = smoothstep(0.42, 0.62, raw_c.g) * smoothstep(0.40, 0.62, raw_c.b) * (1.0 - smoothstep(0.38, 0.54, raw_c.r));
	// Detect miniature courtyard trees, hedges & palms authored inside city blocks/plazas/estates (skip brick/window overlays!)
	float is_garden_leaf = smoothstep(0.03, 0.11, raw_c.g - max(raw_c.r * 0.95, raw_c.b * 1.06)) * (1.0 - copper_mask) * (1.0 - emissive_mask);
	// Detect turquoise/cobalt glazed Islamic & East Asian ceramic domes/tiles (preserve crisp ceramic luster!)
	float is_glazed_ceramic = smoothstep(0.42, 0.62, raw_c.b) * smoothstep(0.42, 0.64, raw_c.g) * (1.0 - smoothstep(0.36, 0.52, raw_c.r));

	// Per-instance + per-sub-house deterministic variation (every block & house reads as an individual hand-built structure!)
	float sub_h = hash21(floor(v_local_pos.xz * 4.5) + floor(v_inst_hash * 128.0));
	float house_var = v_inst_hash.x * 0.55 + sub_h * 0.45;
	float roof_var = v_inst_hash.y * 0.60 + sub_h * 0.40;

	// Stylized-Realistic Victoria 3 Painterly Gamut Harmonization:
	// - Keeps rich historical pigment identity (kiln terracotta, Parisian slate, Venetian ochre, vermilion timber, verdigris copper)
	// - Tames harsh chalky white plaster without turning warm desert sandstone into flat grey!
	float base_luma = dot(base, vec3(0.2126, 0.7152, 0.0722));
	float chroma_sp = max(max(base.r, base.g), base.b) - min(min(base.r, base.g), base.b);
	float sat_tame = mix(0.92, 0.72, smoothstep(0.14, 0.48, chroma_sp)) * mix(1.0, roof_saturation, is_roof * (1.0 - is_garden_leaf)) * (1.0 - emissive_mask * 0.65);
	base = mix(vec3(base_luma), base, sat_tame) * mix(vec3(1.02, 0.99, 0.94), vec3(1.0), emissive_mask * 0.75);

	// Weather terracotta/brick-red into deep kiln-fired clay-sienna (rich warm European/Asian tile & brick, zero neon pink!)
	float hot_red = smoothstep(0.14, 0.42, raw_c.r - max(raw_c.g, raw_c.b)) * (1.0 - emissive_mask) * (1.0 - is_garden_leaf);
	base = mix(base, vec3(base_luma * 0.92) * vec3(1.22, 0.74, 0.52), hot_red * mix(0.26, 0.48, is_roof));
	base = mix(base, base * vec3(0.86, 0.76, 0.56), gold_mask * is_roof * 0.52);

	// Tame chalky over-bright plaster while keeping warm sunlit honey/sandstone tones rich & warm!
	float bright_plaster = smoothstep(0.38, 0.78, base_luma) * (1.0 - emissive_mask) * (1.0 - is_garden_leaf);
	float warm_bias = smoothstep(0.03, 0.14, raw_c.r - raw_c.b);
	vec3 plaster_tame = mix(vec3(0.72, 0.71, 0.69), vec3(0.78, 0.74, 0.65), warm_bias);
	base = mix(base, base * plaster_tame, bright_plaster * mix(0.32, 0.48, is_roof));

	// Per-building subtle architectural weathering & material individuality
	vec3 wall_indiv = mix(vec3(0.90, 0.92, 0.96), vec3(1.10, 1.03, 0.92), house_var);
	vec3 roof_indiv = mix(vec3(0.86, 0.92, 1.04), vec3(1.14, 0.98, 0.88), roof_var);
	base *= mix(wall_indiv, roof_indiv, is_roof * (1.0 - is_plaza)) * mix(1.0, 1.0 / max(dot(wall_indiv, vec3(0.333)), 0.85), is_garden_leaf);

	base *= mix(wall_weathered_darken, roof_albedo_darken, is_roof * (1.0 - gold_mask * 0.45) * (1.0 - is_garden_leaf)) + emissive_mask * (1.0 - wall_weathered_darken);
	float is_dark_roof = is_roof * (1.0 - gold_mask) * (1.0 - is_plaza) * (1.0 - emissive_mask) * (1.0 - is_garden_leaf);
	base = mix(base, max(base, vec3(roof_min_albedo) * vec3(0.86, 0.96, 1.08)), is_dark_roof * 0.85);

	// Stage 4 CC0 Architectural Triplanar PBR + Procedural Stylized-Realistic Facades & Tile Courses
	vec3 pbr_detail = vec3(1.0);
	vec3 pbr_nrm_w = wn;
	float win_emissive = 0.0;
	float win_gloss = 0.0;
	float frag_d = length(v_world_pos - cam_world_pos);
	float closeup = 1.0 - smoothstep(62.0, 210.0, frag_d);
	float ultra_close = 1.0 - smoothstep(26.0, 82.0, frag_d);

	vec3 up_ref = (abs(wn.y) > 0.90) ? vec3(0.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);
	vec3 t_v = normalize(cross(up_ref, wn));
	vec3 b_v = normalize(cross(wn, t_v));

	if (is_garden_leaf > 0.5) {
		// Soft dappled miniature courtyard trees & hedges (no brick/window overlay!)
		float leaf_stip = 0.5 + 0.5 * sin(v_world_pos.x * 78.0 + sin(v_world_pos.z * 62.0) * 1.8) * cos(v_world_pos.y * 85.0);
		pbr_detail = mix(vec3(0.76, 0.84, 0.68), vec3(1.16, 1.14, 0.90), leaf_stip * 0.72 + house_var * 0.28);
	} else if (has_bldg_pbr_tex > 0.5 && emissive_mask < 0.25) {
		// Face-aligned UV in local building space so facades & pitched roofs tile crisply at any building rotation!
		vec2 face_uv = (abs(ln.x) > abs(ln.z)) ? v_local_pos.zy : v_local_pos.xy;
		vec2 roof_uv = v_local_pos.xz;
		vec3 arch_alb = vec3(0.78);
		vec3 arch_nrm = vec3(0.0, 0.0, 1.0);
		if (is_plaza > 0.5) {
			sample_arch_slot(2, roof_uv * 2.8, arch_alb, arch_nrm);
		} else if (is_roof > 0.5) {
			sample_arch_slot(1, roof_uv * 5.6, arch_alb, arch_nrm);
		} else {
			sample_arch_slot(0, face_uv * 5.8, arch_alb, arch_nrm);
		}
		vec3 norm_det = clamp(arch_alb / 0.76, 0.54, 1.40);
		pbr_detail = mix(vec3(1.0), norm_det, mix(0.68, 0.22, clamp(gold_mask + copper_mask + is_glazed_ceramic * 0.5, 0.0, 1.0)));

		float n_amt = mix(0.46, 0.68, is_roof) * mix(0.55, 1.0, closeup) * (1.0 - gold_mask * 0.7);
		vec2 extra_n_xy = vec2(0.0);

		// --- PITCHED ROOF TILE COURSES & STANDING-SEAM / BARREL-TILE RIBS ---
		float is_pitched_roof = is_roof * smoothstep(0.12, 0.42, length(ln.xz)) * (1.0 - is_plaza) * (1.0 - gold_mask);
		if (is_pitched_roof > 0.15 && closeup > 0.05) {
			vec2 slope_t = normalize(vec2(-ln.z, ln.x) + vec2(1e-5, 0.0));
			float along_ridge = dot(v_local_pos.xz, slope_t);
			float down_slope = v_local_pos.y * 1.45;
			// Crisp horizontal overlapping shingle/tile rows + vertical barrel-tile / standing-seam ribs
			float course_ph = down_slope * 92.0;
			float rib_ph = along_ridge * 125.0;
			float course_step = fract(course_ph / 6.28318);
			float course_lip = smoothstep(0.0, 0.18, course_step) * (1.0 - smoothstep(0.84, 1.0, course_step));
			float rib_wave = sin(rib_ph);
			float rib_deriv = cos(rib_ph);
			float tile_mod = mix(0.86, 1.12, course_lip * 0.65 + (0.5 + 0.5 * rib_wave) * 0.35);
			pbr_detail *= mix(1.0, tile_mod, is_pitched_roof * closeup * 0.78);
			extra_n_xy += vec2(rib_deriv * 0.26, (course_step - 0.5) * 0.34) * is_pitched_roof * closeup;
		}

		// --- STYLIZED-REALISTIC MULTI-STORY FACADES: CORNICES, MULLIONED SASH WINDOWS, SILLS & SHOP ARCADES ---
		float wall_mask = (1.0 - is_roof) * (1.0 - is_plaza) * smoothstep(0.022, 0.052, v_local_pos.y) * (1.0 - gold_mask) * (1.0 - copper_mask) * (1.0 - is_glazed_ceramic);
		if (wall_mask > 0.2 && closeup > 0.02) {
			// Story stringcourse & cornice bands every floor + corner stone quoins
			vec2 w_grid = vec2(face_uv.x * 18.5, face_uv.y * 14.5);
			vec2 wf = fract(w_grid);
			vec2 wi = floor(w_grid);

			// Horizontal stone stringcourse molding separating stories (bright sunlit ledge + dark cast shadow lip beneath)
			float cornice_band = smoothstep(0.88, 0.94, wf.y) * (1.0 - smoothstep(0.96, 1.0, wf.y));
			float cornice_sh = smoothstep(0.79, 0.86, wf.y) * (1.0 - smoothstep(0.87, 0.91, wf.y));
			pbr_detail *= mix(1.0, 1.16, cornice_band * wall_mask * closeup * 0.68);
			pbr_detail *= mix(1.0, 0.76, cornice_sh * wall_mask * closeup * 0.62);
			extra_n_xy.y += (cornice_band * 0.35 - cornice_sh * 0.30) * wall_mask * closeup;

			// Upper-story recessed tall Victorian / Haussmannian / Asian sash windows (v_local_pos.y > 0.055)
			float upper_story = smoothstep(0.048, 0.068, v_local_pos.y);
			float in_pane = step(0.25, wf.x) * step(wf.x, 0.75) * step(0.18, wf.y) * step(wf.y, 0.74) * upper_story;
			float in_sill = step(0.20, wf.x) * step(wf.x, 0.80) * step(0.11, wf.y) * step(wf.y, 0.19) * upper_story;
			float in_lintel = step(0.20, wf.x) * step(wf.x, 0.80) * step(0.74, wf.y) * step(wf.y, 0.82) * upper_story;
			float in_jamb = (step(0.19, wf.x) * step(wf.x, 0.81) * step(0.16, wf.y) * step(wf.y, 0.76) * upper_story) - in_pane;

			// Fine window cross-mullion bars (visible crisp at ultra close-up!)
			float mullion_v = (1.0 - smoothstep(0.0, 0.065, abs(wf.x - 0.50))) * in_pane * ultra_close;
			float mullion_h = (1.0 - smoothstep(0.0, 0.070, abs(wf.y - 0.46))) * in_pane * ultra_close;
			float mullion = clamp(mullion_v + mullion_h, 0.0, 1.0);
			float glass_only = in_pane * (1.0 - mullion * 0.85);

			// Ground-floor dark arched shopfront / carriage doors (v_local_pos.y < 0.058)
			float ground_arch = (1.0 - upper_story) * smoothstep(0.015, 0.028, v_local_pos.y)
							  * step(0.20, wf.x) * step(wf.x, 0.80) * step(0.06, wf.y) * step(wf.y, 0.78);

			float w_seed = hash21(wi + floor(v_inst_hash * 97.0));
			float lit = step(0.75, w_seed) * glass_only * wall_mask;
			float shop_lit = step(0.68, w_seed) * ground_arch * wall_mask;

			// Deep sky-tinted glass reflection + warm stone sills/lintels + subtle recessed window bevel normals
			vec3 glass_col = mix(vec3(0.15, 0.21, 0.28), vec3(0.26, 0.34, 0.42), clamp(wn.y * 0.5 + 0.5, 0.0, 1.0));
			pbr_detail = mix(pbr_detail, glass_col, glass_only * wall_mask * 0.82);
			pbr_detail = mix(pbr_detail, vec3(0.18, 0.16, 0.15), ground_arch * wall_mask * 0.68);
			pbr_detail = mix(pbr_detail, vec3(1.24, 1.19, 1.08), clamp(in_sill + in_lintel * 0.85 + mullion * 0.75, 0.0, 1.0) * wall_mask * 0.52);
			pbr_detail = mix(pbr_detail, vec3(0.76, 0.73, 0.68), max(in_jamb, 0.0) * wall_mask * 0.38);
			extra_n_xy += vec2((wf.x - 0.5) * 0.25, (in_sill - in_lintel) * 0.42) * in_pane * wall_mask * ultra_close;

			win_emissive = clamp(lit * 0.64 + shop_lit * 0.38, 0.0, 0.85);
			win_gloss = clamp((glass_only + ground_arch * 0.5) * wall_mask, 0.0, 1.0);
		}

		pbr_nrm_w = normalize(wn + t_v * (arch_nrm.x * n_amt + extra_n_xy.x) + b_v * (arch_nrm.y * n_amt + extra_n_xy.y));
	}

	// Ground-Contact AO + crisp architectural eave-shadow lip + street-level plinth dust!
	float base_ao = mix(0.40, 1.05, smoothstep(0.0, 0.11, v_local_pos.y));
	float eave_band = smoothstep(0.0, 0.026, abs(fract(v_local_pos.y * 14.5) - 0.86));
	float under_eave = smoothstep(-0.35, 0.16, ln.y);
	float eave_ao = mix(clamp(1.0 - 0.36 * eave_ao_strength, 0.40, 0.95), 1.0, eave_band) * mix(clamp(1.0 - 0.30 * eave_ao_strength, 0.48, 0.96), 1.0, under_eave);
	base_ao *= mix(1.0, eave_ao, (1.0 - is_roof * 0.68) * (1.0 - is_plaza) * (1.0 - is_garden_leaf * 0.65) * 0.86);

	float dirt_skirt = (1.0 - smoothstep(0.0, 0.055, v_local_pos.y)) * (1.0 - emissive_mask) * (1.0 - is_garden_leaf);
	vec3 ground_dust = vec3(0.145, 0.132, 0.104);
	vec3 col = base * pbr_detail;
	col = mix(col, mix(col * 0.72, ground_dust, 0.44), dirt_skirt * mix(0.52, 0.24, is_plaza));
	col *= mix(base_ao, 0.86 + 0.14 * base_ao, clamp(emissive_mask + is_plaza * 0.65 + is_garden_leaf * 0.35, 0.0, 1.0));
	col = mix(col, vec3(0.98, 0.80, 0.44), win_emissive * 0.62);

	// Crisp warm golden afternoon sunlit planes vs cool slate-blue shadow side + glazed tile / cornice edge catchlight!
	vec3 L = normalize(sun_dir);
	vec3 V = normalize(cam_world_pos - v_world_pos);
	vec3 H = normalize(L + V);
	float sky_hemi = clamp(pbr_nrm_w.y * 0.5 + 0.5, 0.0, 1.0);
	float sun_catch = clamp(dot(pbr_nrm_w, L), 0.0, 1.0);
	float roof_fresnel = pow(1.0 - clamp(dot(pbr_nrm_w, V), 0.0, 1.0), 2.5);
	float eave_rim = roof_fresnel * (0.20 + 0.62 * is_roof) * (0.28 + 0.72 * sun_catch) * (1.0 - is_garden_leaf * 0.7);
	float ridge_slope = smoothstep(0.16, 0.72, length(ln.xz)) * smoothstep(0.30, 0.90, ln.y);
	float ridge_crest = smoothstep(0.12, 0.45, v_local_pos.y) * (0.55 + 0.45 * ridge_slope);
	float tile_spec_lobe = pow(max(dot(pbr_nrm_w, H), 0.0001), 26.0) * is_roof * (1.0 - is_plaza) * (1.0 - is_garden_leaf);
	float tile_glaze_mask = clamp(is_roof * (1.0 - is_plaza) * (1.0 - is_garden_leaf) * (0.45 + 0.55 * ridge_crest), 0.0, 1.0);

	// Warm sunlit sky hemisphere + cool Mediterranean-slate shadow bounce
	col *= mix(vec3(0.68, 0.79, 0.94), vec3(1.09, 1.03, 0.92), sky_hemi);
	col += col * vec3(0.30, 0.26, 0.20) * (eave_rim * 0.46 + sun_catch * is_roof * (1.0 - is_garden_leaf) * 0.16);
	col += mix(vec3(0.050, 0.060, 0.072), vec3(0.118, 0.104, 0.082), sun_catch) * ridge_crest * is_dark_roof * roof_ridge_highlight * (0.42 + 0.58 * roof_fresnel);
	col += vec3(0.17, 0.16, 0.14) * tile_spec_lobe * roof_ridge_highlight * 0.36;

	// Window sky-glint fresnel so miniature glass facades sparkle subtly at grazing angles!
	if (win_gloss > 0.1) {
		float win_fres = pow(1.0 - clamp(dot(pbr_nrm_w, V), 0.0, 1.0), 3.0);
		col += vec3(0.22, 0.30, 0.40) * win_fres * win_gloss * 0.48 * (1.0 - win_emissive);
	}

	float back_shadow = (1.0 - sun_catch) * (1.0 - emissive_mask);
	col += vec3(0.016, 0.023, 0.036) * back_shadow;

	// Winter snow dusting on upward-facing 3D roofs, plazas, towers & garden canopies!
	if (v_winter_snow > 0.04) {
		float up_face = smoothstep(0.35, 0.78, wn.y);
		float roof_dust = clamp(max(is_roof * 0.92, is_plaza * 0.75) * up_face * v_winter_snow * (1.0 - emissive_mask * 0.9) * (1.0 - gold_mask * 0.65), 0.0, 0.86);
		vec3 snow_roof = mix(vec3(0.58, 0.68, 0.84), vec3(0.88, 0.93, 0.99), sky_hemi);
		col = mix(col, snow_roof, roof_dust);
	}

	// Glossy wave-splashed wet masonry/timber tide-line band on stone quays, harbor piers & river bridge piers!
	float quay_wet = 0.0;
	if (v_world_pos.y < water_level + 0.30) {
		float tide_stain_n = (noise2d(v_world_pos.xz * 12.0 + vec2(4.1, 7.3)) - 0.5) * 0.045;
		quay_wet = (1.0 - smoothstep(water_level - 0.02, water_level + 0.24 + tide_stain_n, v_world_pos.y)) * (1.0 - emissive_mask);
		col *= mix(1.0, 0.46, quay_wet * 0.90);
	}

	// Apply vertex-evaluated cloud shadows & aerial depth fog matching terrain 1:1
	col *= v_cloud_mul;
	float fog = v_fog;
	col = mix(col, v_fog_col, fog);

	ALBEDO = col;
	METALLIC = clamp(gold_mask * 0.52 + copper_mask * 0.30 + win_gloss * 0.24, 0.0, 0.58);
	float base_rgh = clamp(0.76 - is_roof * 0.16 - gold_mask * 0.32 - copper_mask * 0.18 - is_glazed_ceramic * 0.26 - emissive_mask * 0.34 - win_gloss * 0.56 + dirt_skirt * 0.10 + is_garden_leaf * 0.16, 0.14, 0.94);
	float glazed_rgh = mix(base_rgh, roof_glaze_roughness, tile_glaze_mask * (0.45 + 0.55 * is_dark_roof) * (1.0 - v_winter_snow * 0.8));
	ROUGHNESS = mix(glazed_rgh, 0.22, quay_wet * 0.88);
	SPECULAR = mix(mix(0.28, 0.68, clamp(gold_mask * 0.78 + copper_mask * 0.52 + is_glazed_ceramic * 0.66 + tile_glaze_mask * 0.64 + emissive_mask * 0.45 + win_gloss * 0.82, 0.0, 1.0)) * (1.0 - is_garden_leaf * 0.55), 0.58, quay_wet * 0.85);
	AO = mix(base_ao, 1.0, emissive_mask);
	AO_LIGHT_AFFECT = 0.44;
	EMISSION = (base * emissive_mask * 0.45 + vec3(0.96, 0.74, 0.34) * win_emissive * 0.52) * (1.0 - fog * 0.85);
	NORMAL = normalize((VIEW_MATRIX * vec4(pbr_nrm_w, 0.0)).xyz);
}

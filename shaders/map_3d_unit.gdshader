shader_type spatial;
render_mode cull_back, diffuse_lambert, specular_schlick_ggx;

uniform float time_sec = 0.0;
uniform vec3 cam_world_pos = vec3(800.0, 400.0, 500.0);
uniform vec3 sun_dir = vec3(0.573, 0.515, 0.637);
uniform float linearize_instance_color = 1.0;

varying vec3 v_mesh_col;
varying vec3 v_fac_col;
varying vec4 v_flags;
varying vec2 v_uv;
varying vec3 v_local_pos;
varying vec3 v_world_pos;
varying vec3 v_world_n;

void vertex() {
	// COLOR.rgb is untouched linear COLOR_0 from the imported .glb (MultiMesh use_colors is false).
	// INSTANCE_CUSTOM.rgb carries the nation's uniform/banner color; INSTANCE_CUSTOM.a packs flags + phase.
	v_mesh_col = COLOR.rgb;
	vec3 ic = INSTANCE_CUSTOM.rgb;
	if (dot(ic, ic) < 0.001) {
		ic = vec3(0.22, 0.38, 0.62);
	}
	v_fac_col = (linearize_instance_color > 0.5) ? pow(max(ic, vec3(0.0)), vec3(2.2)) : ic;

	float packed = max(INSTANCE_CUSTOM.a, 0.0);
	int fl = int(floor(packed + 0.0005));
	float phase_01 = fract(packed);
	float is_march = float(fl & 1);
	float is_fight = float((fl >> 1) & 1);
	float is_naval = float((fl >> 2) & 1);
	v_flags = vec4(phase_01, is_march, is_fight, is_naval);
	v_uv = UV;

	vec3 pos = VERTEX;
	float phase = phase_01 * 6.2831853;

	// 1) Wind-flutter animation on regimental banners, cavalry pennants & square sails (UV.y > 0.90)
	if (UV.y > 0.90) {
		float gust = sin(time_sec * 5.0 + phase + pos.z * 9.5 + pos.y * 3.8);
		float dist_w = clamp(abs(pos.z) * 1.4 + abs(pos.x) * 0.9, 0.0, 0.85);
		pos.x += gust * 0.026 * dist_w;
		pos.y += cos(time_sec * 3.6 + phase + pos.z * 7.0) * 0.010 * dist_w;
	}

	// 2) Land marching stride cadence & active battle volley recoil (boots/hooves/wheels stay planted on terrain!)
	if (is_naval < 0.5) {
		float above_base = smoothstep(0.012, 0.11, pos.y);
		if (is_march > 0.5) {
			float stride = abs(sin(time_sec * 6.4 + phase));
			float sway = sin(time_sec * 6.4 + phase);
			pos.y += stride * 0.020 * above_base;
			pos.x += sway * 0.011 * above_base * clamp(pos.y, 0.0, 1.0);
		} else if (is_fight > 0.5) {
			float pulse = pow(max(0.0, sin(time_sec * 3.6 + phase)), 10.0);
			pos.z -= pulse * 0.030 * above_base;
			pos.y += pulse * 0.008 * above_base;
		}
	} else {
		// 3) Gentle oceanic swell pitch & roll for naval warships
		float bob = sin(time_sec * 1.85 + phase) * 0.016;
		float roll_a = sin(time_sec * 1.35 + phase * 1.7) * 0.055;
		float pitch_a = cos(time_sec * 1.65 + phase * 1.3) * 0.028;
		pos.y += bob + pos.x * roll_a + pos.z * pitch_a;
		pos.x -= pos.y * roll_a * 0.5;
	}

	v_local_pos = pos;
	VERTEX = pos;
	v_world_pos = (MODEL_MATRIX * vec4(pos, 1.0)).xyz;
	v_world_n = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Luminance-preserving faction uniform dyeing via UV.x mask (rich deep scarlet/navy/emerald without pink washout)
	float tint_w = smoothstep(0.08, 0.82, clamp(v_uv.x, 0.0, 1.0));
	float cloth_lum = clamp(dot(v_mesh_col, vec3(0.299, 0.587, 0.114)), 0.18, 1.15);
	vec3 dyed = v_fac_col * (cloth_lum * 1.28);
	vec3 base = mix(v_mesh_col, dyed, tint_w);

	// Material roughness / metallic classification encoded cleanly in UV.y
	float m_cls = v_uv.y;
	float rough = 0.84;
	float metal = 0.02;
	float spec = 0.35;
	if (m_cls > 0.90) {
		rough = 0.78;
		metal = 0.0;
		spec = 0.25;
	} else if (m_cls > 0.70) {
		rough = 0.22;
		metal = 0.88;
		spec = 0.78;
	} else if (m_cls > 0.45) {
		rough = 0.42;
		metal = 0.54;
		spec = 0.55;
	} else if (m_cls > 0.20) {
		rough = 0.60;
		metal = 0.05;
		spec = 0.42;
	}

	// Crisp natural ground-contact AO + sky/earth hemisphere shading + Victorian sunlit metallic rim!
	vec3 wn = normalize(v_world_n);
	vec3 view_dir = normalize(cam_world_pos - v_world_pos);
	float ndv = clamp(dot(wn, view_dir), 0.0, 1.0);
	float rim = pow(1.0 - ndv, 2.6) * max(0.0, dot(wn, normalize(sun_dir)) * 0.58 + 0.42);
	float hemi = clamp(wn.y * 0.5 + 0.5, 0.0, 1.0);
	float base_ao = mix(0.68, 1.04, smoothstep(-0.01, 0.14, v_local_pos.y));
	vec3 env_tint = mix(vec3(0.84, 0.82, 0.78), vec3(1.06, 1.05, 1.02), hemi);

	vec3 col = base * base_ao * env_tint + vec3(0.96, 0.89, 0.74) * rim * (0.15 + metal * 0.22);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.28));
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = spec;

	// Subtle cloth sunlit warmth + active battle rhythmic muzzle flash on forward gun tips
	vec3 emis = vec3(0.0);
	if (m_cls > 0.90) {
		emis += base * 0.12;
	}
	if (v_flags.z > 0.5 && v_flags.w < 0.5) {
		float phase = v_flags.x * 6.2831853;
		float flash = pow(max(0.0, sin(time_sec * 3.6 + phase)), 14.0);
		float muzzle_zone = smoothstep(0.24, 0.39, v_local_pos.z) * smoothstep(0.16, 0.34, v_local_pos.y);
		emis += vec3(1.8, 0.95, 0.32) * flash * muzzle_zone * 1.4;
	}
	EMISSION = emis;
}

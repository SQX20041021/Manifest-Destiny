shader_type canvas_item;

uniform sampler2D dem_tex : filter_linear, repeat_enable;
uniform sampler2D grain_tex : filter_linear, repeat_enable;
uniform sampler2D pol_tex : filter_linear, repeat_enable;
uniform float has_pol_tex = 0.0;
uniform float base_y = 147.0;
uniform float base_w = 1600.0;
uniform float base_h = 706.25;
uniform float relief_enable = 1.0;
uniform float zoom_level = 1.0;
uniform float cold_level = 0.0;

varying vec2 v_base_pos;

void vertex() {
	v_base_pos = VERTEX;
}

float sample_dem16(vec2 p) {
	vec4 d = texture(dem_tex, p);
	return (d.r * 255.0 * 256.0 + d.g * 255.0) / 65535.0;
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (relief_enable > 0.5 && COLOR.a > 0.95) {
		vec2 uv = vec2(
			fract(v_base_pos.x / base_w),
			clamp((v_base_pos.y - base_y) / base_h, 0.0005, 0.9995)
		);
		vec4 dem_c = texture(dem_tex, uv);
		float elev = (dem_c.r * 255.0 * 256.0 + dem_c.g * 255.0) / 65535.0;
		vec2 dxy = vec2(1.0 / 4096.0, 1.0 / 1808.0);
		float h_l = sample_dem16(vec2(fract(uv.x - dxy.x), uv.y));
		float h_r = sample_dem16(vec2(fract(uv.x + dxy.x), uv.y));
		float h_u = sample_dem16(vec2(uv.x, clamp(uv.y - dxy.y, 0.0005, 0.9995)));
		float h_d = sample_dem16(vec2(uv.x, clamp(uv.y + dxy.y, 0.0005, 0.9995)));
		float sx = -7.2 * (h_r - h_l);
		float sy = -7.2 * (h_d - h_u);
		float denom = length(vec2(sx, sy)) * 0.65 + 1.0;
		float s1 = (sx * 0.707 + sy * 0.707 + 0.58) / denom;
		float s2 = (sx * 0.92 + sy * 0.38 + 0.58) / denom;
		float rel = clamp(s1 * 0.68 + s2 * 0.32, 0.12, 0.94);
		float elev_mod = mix(1.03, 0.89, smoothstep(0.05, 0.54, elev));
		float shade = (0.83 + rel * 0.30) * elev_mod;
		col *= shade;
		// Exact vector-aligned inward country perimeter shading matching map_paper.gdshader (zero dem.b clipping!)
		if (has_pol_tex > 0.5) {
			vec4 pol = texture(pol_tex, uv);
			vec2 r2 = dxy * 9.0;
			vec4 p2a = texture(pol_tex, vec2(fract(uv.x + r2.x), clamp(uv.y + r2.y, 0.0005, 0.9995)));
			vec4 p2b = texture(pol_tex, vec2(fract(uv.x - r2.x), clamp(uv.y + r2.y, 0.0005, 0.9995)));
			vec4 p2c = texture(pol_tex, vec2(fract(uv.x + r2.x), clamp(uv.y - r2.y, 0.0005, 0.9995)));
			vec4 p2d = texture(pol_tex, vec2(fract(uv.x - r2.x), clamp(uv.y - r2.y, 0.0005, 0.9995)));
			float rim = 0.25 * (
				smoothstep(0.04, 0.16, max(1.0 - p2a.a, p2a.a * length(p2a.rgb - pol.rgb))) +
				smoothstep(0.04, 0.16, max(1.0 - p2b.a, p2b.a * length(p2b.rgb - pol.rgb))) +
				smoothstep(0.04, 0.16, max(1.0 - p2c.a, p2c.a * length(p2c.rgb - pol.rgb))) +
				smoothstep(0.04, 0.16, max(1.0 - p2d.a, p2d.a * length(p2d.rgb - pol.rgb)))
			);
			if (rim > 0.005) {
				float lum = dot(col, vec3(0.299, 0.587, 0.114));
				vec3 sat_col = mix(vec3(lum), col, 1.36) * vec3(0.80, 0.77, 0.73);
				col = mix(col, sat_col, rim * 0.44);
			}
		}
		vec2 g_uv = uv * vec2(18.0, 7.9453);
		float g1 = texture(grain_tex, g_uv).r;
		float grain = (g1 - 0.12) * clamp(0.12 / sqrt(max(zoom_level, 0.25)), 0.04, 0.12);
		col += vec3(grain * 0.24, grain * 0.21, grain * 0.15);
		col = mix(col, col * vec3(1.01, 1.00, 0.97), 0.35);
		float lat = abs(79.453125 * (1.0 - 2.0 * uv.y));
		float frost = smoothstep(46.0, 72.0, lat) * cold_level * 0.22;
		col = mix(col, vec3(0.92, 0.95, 0.97), frost);
		col = clamp(col, vec3(0.0), vec3(1.0));
	}
	COLOR = vec4(col, COLOR.a);
}

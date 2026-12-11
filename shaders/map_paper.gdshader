shader_type canvas_item;

uniform sampler2D grain_tex : repeat_enable, filter_linear;
uniform sampler2D dem_tex : repeat_enable, filter_linear;
uniform sampler2D pol_tex : repeat_enable, filter_linear;
uniform float has_dem_tex = 0.0;
uniform float has_pol_tex = 0.0;
uniform float cold_level : hint_range(0.0, 1.0) = 0.0;
uniform float zoom_level : hint_range(0.5, 8.0) = 1.0;
uniform float vignette_strength : hint_range(0.0, 0.5) = 0.14;
uniform float white_base : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 safe_uv = vec2(fract(UV.x), clamp(UV.y, 0.0003, 0.9997));
	// 8192x3616 world_atlas.png already bakes pixel-exact seaward coastal drop-shadow,
	// inward country perimeter gradient, thin crisp borders, and elevation relief —
	// zero dem.b clipping, zero double-shadowing, and ultra-fast 2-tap fragment cost!
	vec4 base = texture(TEXTURE, safe_uv);
	vec3 col = base.rgb;

	// Subtle paper fiber tooth (single-tap optimized for 60+ FPS panning)
	vec2 g_uv = safe_uv * vec2(18.0, 7.9453);
	float g1 = texture(grain_tex, g_uv).r;
	float grain = (g1 - 0.12) * clamp(0.12 / sqrt(zoom_level), 0.04, 0.12);
	col = col + vec3(grain * 0.24, grain * 0.21, grain * 0.15);

	// Subtle warm parchment daylight lift
	col = mix(col, col * vec3(1.01, 1.00, 0.97), 0.35);

	// Dynamic winter frost at high latitudes
	float lat = abs(79.453125 * (1.0 - 2.0 * safe_uv.y));
	float polar_mask = smoothstep(46.0, 72.0, lat);
	float frost = polar_mask * cold_level * 0.22;
	col = mix(col, vec3(0.92, 0.95, 0.97), frost);

	// Gentle parchment sheet edge patina
	float edge_y = smoothstep(0.0, 0.045, safe_uv.y) * smoothstep(1.0, 0.955, safe_uv.y);
	col = mix(col * vec3(0.84, 0.80, 0.72), col, 1.0 - (1.0 - edge_y) * vignette_strength * 2.2);

	col = mix(col, mix(col, vec3(0.94, 0.91, 0.85), 0.22), white_base);
	COLOR = vec4(clamp(col, vec3(0.0), vec3(1.0)), base.a);
}

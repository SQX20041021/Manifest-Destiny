shader_type canvas_item;

uniform float time_sec : hint_range(0.0, 10000.0) = 0.0;
uniform float wave_amp : hint_range(0.0, 0.15) = 0.036;
uniform float wave_freq : hint_range(1.0, 20.0) = 6.2;
uniform float wind_speed : hint_range(0.0, 10.0) = 2.6;
uniform float hoist_anchor : hint_range(0.0, 0.3) = 0.04;

void fragment() {
	vec2 uv = UV;
	float pin = clamp((uv.x - hoist_anchor) / max(0.001, 1.0 - hoist_anchor), 0.0, 1.0);
	float phase = uv.x * wave_freq - time_sec * wind_speed + uv.y * 1.65;
	float fold = sin(phase) + 0.42 * sin(phase * 1.9 + 1.1);
	vec2 sample_uv = vec2(
		clamp(uv.x - fold * wave_amp * 0.18 * pin, 0.0, 1.0),
		clamp(uv.y + fold * wave_amp * pin, 0.0, 1.0)
	);
	vec4 col = texture(TEXTURE, sample_uv);

	// Cloth fold lighting & subtle silk weave
	float slope = cos(phase) * pin;
	float shade = 1.0 + slope * 0.22 - (1.0 - uv.y) * 0.04;
	float weave = (sin(uv.x * 96.0) * cos(uv.y * 54.0)) * 0.025;
	// Soft flutter cutout at extreme flying edge
	float flutter_top = max(0.0, sin(uv.x * 4.5 - time_sec * wind_speed)) * wave_amp * 0.55 * pin;
	if (uv.y < flutter_top * 0.35 || uv.y > 1.0 - flutter_top * 0.35) {
		col.a *= smoothstep(0.0, 0.025, min(uv.y - flutter_top * 0.35, 1.0 - flutter_top * 0.35 - uv.y));
	}
	col.rgb = clamp(col.rgb * shade + vec3(weave), 0.0, 1.0);
	COLOR = col * COLOR;
}

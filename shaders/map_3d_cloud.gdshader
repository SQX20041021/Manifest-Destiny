shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;

uniform float cloud_alpha : hint_range(0.0, 1.0) = 0.34;
varying vec3 v_world_pos;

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
	return mix(
		mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
		mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x),
		f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 c = UV * 2.0 - vec2(1.0);
	float r = length(c * vec2(1.0, 1.25));
	float mask = 1.0 - smoothstep(0.18, 0.96, r);
	vec2 wuv = v_world_pos.xz * 0.16;
	float f1 = noise2d(wuv);
	float f2 = noise2d(wuv * 2.3 + vec2(7.4, 3.1));
	float f3 = noise2d(wuv * 4.8 - vec2(2.7, 8.9));
	float wisp = f1 * 0.56 + f2 * 0.30 + f3 * 0.14;
	float alpha = mask * smoothstep(0.28, 0.78, wisp) * cloud_alpha;
	vec3 sunlit = mix(vec3(0.89, 0.91, 0.94), vec3(0.99, 0.98, 0.95), smoothstep(0.35, 0.85, f2));
	ALBEDO = sunlit;
	ALPHA = alpha;
}

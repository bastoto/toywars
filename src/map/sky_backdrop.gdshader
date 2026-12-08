shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// What you see through the window: bright sky gradient, soft cartoon clouds, a hedge line.

uniform vec4 sky_top : source_color = vec4(0.35, 0.62, 0.98, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.80, 0.92, 1.0, 1.0);
uniform vec4 hedge : source_color = vec4(0.30, 0.62, 0.28, 1.0);
uniform float brightness = 1.15;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = mix(sky_top.rgb, sky_bottom.rgb, smoothstep(0.0, 1.0, uv.y));
	// clouds
	float n = noise(uv * vec2(6.0, 3.0) + vec2(TIME * 0.01, 0.0)) * 0.6 + noise(uv * vec2(14.0, 7.0)) * 0.4;
	float cloud = smoothstep(0.58, 0.68, n) * smoothstep(0.75, 0.25, uv.y);
	col = mix(col, vec3(1.0), cloud * 0.9);
	// hedge / tree line at the bottom
	float h = 0.78 + 0.05 * noise(vec2(uv.x * 18.0, 0.0)) + 0.03 * sin(uv.x * 40.0);
	float hm = smoothstep(h, h + 0.01, uv.y);
	col = mix(col, hedge.rgb * (0.8 + 0.4 * noise(uv * 60.0)), hm);
	ALBEDO = col * brightness;
}

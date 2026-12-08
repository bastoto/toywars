shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
// What you see through the window: sky gradient, soft cartoon clouds, a hedge line, and the time of
// day (sun or moon disc with a glow, a warm horizon band, stars). Every look is a parameter set by
// Lighting (src/map/lighting.gd), so all times of day share this one shader.

uniform vec4 sky_top : source_color = vec4(0.35, 0.62, 0.98, 1.0);
uniform vec4 sky_bottom : source_color = vec4(0.80, 0.92, 1.0, 1.0);
uniform vec4 hedge : source_color = vec4(0.30, 0.62, 0.28, 1.0);
uniform float brightness = 1.15;
uniform vec4 horizon_glow : source_color = vec4(1.0, 0.85, 0.6, 1.0);
uniform float horizon_amount = 0.0;          // warm band above the hedge (golden hour)
uniform vec4 cloud_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform vec4 cloud_shade : source_color = vec4(0.78, 0.84, 0.95, 1.0);
uniform float cloud_amount = 0.9;
uniform vec2 sun_uv = vec2(0.62, 0.2);       // disc centre in UV space (0,0 = top left)
uniform vec4 sun_color : source_color = vec4(1.0, 0.95, 0.8, 1.0);
uniform float sun_size = 0.035;
uniform float sun_glow = 0.0;
uniform float sun_energy = 2.5;              // HDR: > 1 blooms
uniform float moon = 0.0;                    // 1 = draw a crescent moon instead of a round sun
uniform float stars = 0.0;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	vec2 uv = UV;
	vec3 col = mix(sky_top.rgb, sky_bottom.rgb, smoothstep(0.0, 1.0, uv.y));
	// warm horizon band (golden hour / dawn)
	col = mix(col, horizon_glow.rgb, horizon_amount * smoothstep(0.3, 0.8, uv.y));
	// stars (night): sparse twinkling points in the upper sky
	if (stars > 0.0) {
		vec2 g = uv * vec2(220.0, 120.0);
		float hs = hash(floor(g));
		float d = length(fract(g) - 0.5);
		float tw = 0.6 + 0.4 * sin(TIME * 2.0 + hs * 40.0);
		col += vec3(0.9, 0.95, 1.0) * step(0.985, hs) * smoothstep(0.22, 0.0, d) * tw * stars * smoothstep(0.78, 0.2, uv.y) * 2.0;
	}
	// sun / moon disc with a soft glow (aspect-corrected: the quad is 560 x 300)
	vec2 dv = (uv - sun_uv) * vec2(1.87, 1.0);
	float r = length(dv);
	float disc = smoothstep(sun_size, sun_size * 0.85, r);
	if (moon > 0.5) {
		disc *= smoothstep(sun_size * 0.8, sun_size, length(dv - vec2(sun_size * 0.42, -sun_size * 0.18)));
	}
	col += sun_color.rgb * sun_glow * exp(-r * r / (sun_size * sun_size * 22.0));
	// clouds, lit from the sun's side
	vec2 cuv = uv * vec2(6.0, 3.0) + vec2(TIME * 0.01, 0.0);
	float n = noise(cuv) * 0.6 + noise(uv * vec2(14.0, 7.0)) * 0.4;
	float cloud = smoothstep(0.58, 0.68, n) * smoothstep(0.75, 0.25, uv.y);
	float lit = clamp(0.5 + (noise(cuv + normalize(sun_uv - uv + 1e-4) * 0.35) - n) * 3.0, 0.0, 1.0);
	vec3 cc = mix(cloud_shade.rgb, cloud_color.rgb, lit);
	col = mix(col, cc, cloud * cloud_amount);
	col = mix(col, sun_color.rgb * sun_energy, disc * (1.0 - cloud * cloud_amount * 0.8));
	// hedge / tree line at the bottom
	float h = 0.78 + 0.05 * noise(vec2(uv.x * 18.0, 0.0)) + 0.03 * sin(uv.x * 40.0);
	float hm = smoothstep(h, h + 0.01, uv.y);
	col = mix(col, hedge.rgb * (0.8 + 0.4 * noise(uv * 60.0)), hm);
	ALBEDO = col * brightness;
}

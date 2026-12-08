shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
// Waving team flag. The mesh is a subdivided plane in the ZY plane starting at the pole (z = 0).
// A travelling wave grows from the pole to the free end; the emblem (star) and hem are procedural.

uniform vec4 color : source_color = vec4(0.3, 0.8, 0.3, 1.0);
uniform vec4 emblem : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float flag_len = 3.2;
uniform float flag_h = 2.0;
uniform float wave = 0.32;
uniform float speed = 6.0;

varying vec2 fuv;

float sd_star5(vec2 p, float r, float rf) {
	const vec2 k1 = vec2(0.809016994375, -0.587785252292);
	const vec2 k2 = vec2(-0.809016994375, -0.587785252292);
	p.x = abs(p.x);
	p -= 2.0 * max(dot(k1, p), 0.0) * k1;
	p -= 2.0 * max(dot(k2, p), 0.0) * k2;
	p.x = abs(p.x);
	p.y -= r;
	vec2 ba = rf * vec2(-k1.y, k1.x) - vec2(0.0, 1.0);
	float h = clamp(dot(p, ba) / dot(ba, ba), 0.0, r);
	return length(p - ba * h) * sign(p.y * ba.x - p.x * ba.y);
}

void vertex() {
	float t = clamp(VERTEX.z / flag_len, 0.0, 1.0);
	float ph = VERTEX.z * 2.2 - TIME * speed + VERTEX.y * 0.5;
	float amp = wave * (0.15 + t);
	VERTEX.x += sin(ph) * amp;
	VERTEX.y -= t * t * 0.18;
	float dxdz = cos(ph) * 2.2 * amp;
	NORMAL = normalize(vec3(1.0, 0.0, -dxdz));
	fuv = vec2(t, VERTEX.y / flag_h + 0.5);
}

void fragment() {
	vec3 col = color.rgb;
	vec2 p = (fuv - vec2(0.42, 0.5)) * vec2(flag_len / flag_h, 1.0);
	float d = sd_star5(p, 0.3, 0.45);
	float aa = fwidth(d) * 1.2;
	col = mix(col, emblem.rgb, 1.0 - smoothstep(-aa, aa, d));
	// darker hem along the free edge and the stitched sleeve at the pole
	float hem = smoothstep(0.93, 0.95, fuv.x) + (1.0 - smoothstep(0.05, 0.07, fuv.x));
	col *= 1.0 - 0.22 * clamp(hem, 0.0, 1.0);
	// soft shading in the wave troughs
	ALBEDO = col;
	ROUGHNESS = 0.78;
	SPECULAR = 0.3;
	RIM = 0.3;
	RIM_TINT = 0.6;
	BACKLIGHT = col * 0.45;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

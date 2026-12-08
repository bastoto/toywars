shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;
// Capture-zone "energy curtain": fades out with height, bright rising bands, glowing rim at the ground.
// Mesh: open cylinder (or capped) of height `height`, centred at its middle.

uniform vec4 zone_color : source_color = vec4(1.0, 1.0, 1.0, 0.25);
uniform float height = 7.0;

varying float hy;

void vertex() {
	hy = VERTEX.y / height + 0.5;
}

void fragment() {
	float fade = pow(1.0 - clamp(hy, 0.0, 1.0), 1.6);
	float bands = 0.5 + 0.5 * sin(hy * 26.0 - TIME * 3.5);
	bands = smoothstep(0.75, 1.0, bands);
	float base = smoothstep(0.12, 0.0, hy);
	float fres = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.0);
	float a = zone_color.a * (fade * (0.45 + 1.4 * bands) + base * 1.2) * (0.5 + 1.0 * fres);
	ALBEDO = zone_color.rgb * a * 4.0;
}

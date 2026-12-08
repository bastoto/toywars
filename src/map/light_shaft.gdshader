shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Fake sun shafts through the window for the tiers without volumetric fog (Low/Switch, Medium):
// a few additive planes inside the beam prism (see Lighting._shaft_cards). Faces fade towards their
// edges, at grazing angles, near the camera, along the beam and where they cut into geometry, so no
// hard line ever shows. UV.x = across the face, UV.y = along the beam (0 at the window);
// UV2 = cross-section coordinates of the window (draws the mullion shadows).

uniform vec4 color : source_color = vec4(1.0, 0.85, 0.6, 1.0);
uniform float intensity = 0.12;
uniform vec2 mullions = vec2(0.5, 0.5);      // cross-section position of the window bars (-1 = none)
uniform float soft_depth = 6.0;              // world units over which the shaft fades into geometry
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}

void fragment() {
	// flat bright core with defined (but never hard) edges
	float across = smoothstep(0.0, 0.16, UV.x) * smoothstep(1.0, 0.84, UV.x);
	float along = smoothstep(0.02, 0.3, UV.y) * mix(1.0, 0.12, pow(clamp(UV.y, 0.0, 1.0), 0.8));   // fades in off the window: eight planes meet there
	float facing = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float grazing = pow(smoothstep(0.12, 0.85, facing), 1.5);   // planes seen edge-on would read as bright stripes
	// window bars cast darker bands into the beam
	float bars = 1.0;
	// (dark gaps: each pane reads as its own beam)
	if (mullions.x >= 0.0) { bars *= mix(0.06, 1.0, smoothstep(0.015, 0.05, abs(UV2.x - mullions.x))); }
	if (mullions.y >= 0.0) { bars *= mix(0.06, 1.0, smoothstep(0.015, 0.05, abs(UV2.y - mullions.y))); }
	// slow drifting streaks
	float streak = 0.8 + 0.4 * noise(vec2(UV2.x * 9.0 + TIME * 0.05, UV.y * 2.0 - TIME * 0.03));
	// soft intersection with the room and fade near the camera
	float depth = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
	float scene_z = -v.z / v.w;
	float frag_z = -VERTEX.z;
	float prox = clamp((scene_z - frag_z) / soft_depth, 0.0, 1.0);
	float near = smoothstep(3.0, 16.0, frag_z);
	ALBEDO = color.rgb * intensity * across * along * grazing * bars * streak * prox * near;
}

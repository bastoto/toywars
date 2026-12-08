shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// Printed fabric (rug play-mat, duvet, pillow, curtains): a print texture mapped either flat over the
// object's XZ footprint (mapping 0: rugs) or triplanar-tiled in object space (mapping 1), plus a tiling
// weave normal map and a soft sheen at grazing angles. Object space -> no UVs needed on the mesh.

uniform vec4 tint : source_color = vec4(1.0);
uniform bool use_print = false;
uniform sampler2D print_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform int mapping = 0;
uniform vec2 plane_size = vec2(64.0, 44.0);
uniform float print_scale = 0.04;
uniform sampler2D weave_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float weave_scale = 0.12;
uniform float weave_depth = 1.0;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform float sheen : hint_range(0.0, 1.0) = 0.35;
uniform float edge_darken : hint_range(0.0, 1.0) = 0.15;

varying vec3 opos;
varying vec3 onrm;

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	// triplanar tangent frame (mesh has no tangents)
	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * abs(NORMAL.x) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.y) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * abs(NORMAL.x) + vec3(0.0, 0.0, -1.0) * abs(NORMAL.y) + vec3(0.0, 1.0, 0.0) * abs(NORMAL.z));
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy) * w.x + texture(t, p.xz) * w.y + texture(t, p.xy) * w.z;
}

void fragment() {
	vec3 w = pow(abs(onrm), vec3(4.0));
	w /= max(dot(w, vec3(1.0)), 0.0001);
	vec3 col = tint.rgb;
	if (use_print) {
		if (mapping == 0) {
			col *= texture(print_tex, vec2(opos.x / plane_size.x + 0.5, opos.z / plane_size.y + 0.5)).rgb;
		} else {
			col *= tri(print_tex, opos * print_scale, w).rgb;
		}
	}
	// soft crevices where the cloth bends (normal turning away from the dominant axis)
	float m = max(abs(onrm.x), max(abs(onrm.y), abs(onrm.z)));
	col *= 1.0 - edge_darken * clamp((1.0 - m) * 3.0, 0.0, 1.0);
	ALBEDO = col;
	NORMAL_MAP = tri(weave_normal, opos * weave_scale, w).rgb;
	NORMAL_MAP_DEPTH = weave_depth;
	ROUGHNESS = roughness_value;
	SPECULAR = 0.25;
	RIM = sheen;
	RIM_TINT = 0.85;
}

shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Shared "molded toy plastic" surface. Colour comes from the per-instance `tint` (unmerged meshes) or
// from vertex colours baked by MeshMerge (merged meshes), so one material can draw many colours in a
// single draw call. Vertex alpha < 1 marks bevelled edges (MeshGen.rounded_box), which catch light.
// Finish: object-space micro-noise (EDM spark-erosion texture) breaks up the gloss, plus clearcoat + rim.
// LOW (quality 0) skips the noise.

uniform vec4 albedo : source_color = vec4(1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.36;
uniform float specular_amount : hint_range(0.0, 1.0) = 0.55;
uniform float clearcoat_amount : hint_range(0.0, 1.0) = 0.35;
uniform float clearcoat_rough : hint_range(0.0, 1.0) = 0.25;
uniform float rim_amount : hint_range(0.0, 1.0) = 0.22;
uniform float rim_tint_amount : hint_range(0.0, 1.0) = 0.6;
uniform float edge_highlight : hint_range(0.0, 1.0) = 0.22;
uniform float micro_strength : hint_range(0.0, 2.0) = 1.0;
uniform float micro_scale = 5.0;
uniform float backlight_amount : hint_range(0.0, 1.0) = 0.0;
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 tint = vec4(1.0);

varying vec3 opos;
varying vec4 vcol;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float hash31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash31(i + vec3(0, 0, 0)), hash31(i + vec3(1, 0, 0)), f.x),
				   mix(hash31(i + vec3(0, 1, 0)), hash31(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(hash31(i + vec3(0, 0, 1)), hash31(i + vec3(1, 0, 1)), f.x),
				   mix(hash31(i + vec3(0, 1, 1)), hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	opos = VERTEX;
	vcol = vec4(srgb_to_linear(COLOR.rgb * tint.rgb), COLOR.a);
}

void fragment() {
	vec3 base = albedo.rgb * vcol.rgb;
	float edge = clamp(1.0 - vcol.a, 0.0, 1.0);
	// bevels: a touch lighter and glossier (light catching the rounded mould edge)
	base = mix(base, min(base * 1.35 + vec3(0.025), vec3(1.0)), edge * edge_highlight * 2.5);
	float rough = roughness - edge * 0.12;
#ifndef LOW
	float n = vnoise(opos * micro_scale) * 0.65 + vnoise(opos * micro_scale * 3.7) * 0.35;
	rough += micro_strength * 0.16 * (n - 0.5);
	base *= 1.0 - micro_strength * 0.05 * (n - 0.5);
#endif
	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metallic_amount;
	SPECULAR = specular_amount;
	CLEARCOAT = clearcoat_amount;
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	RIM = rim_amount;
	RIM_TINT = rim_tint_amount;
	BACKLIGHT = base * backlight_amount;
}

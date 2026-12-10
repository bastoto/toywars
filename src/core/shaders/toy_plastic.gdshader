shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Shared "molded toy plastic" surface. Colour comes from the per-instance `tint` (unmerged meshes) or
// from vertex colours baked by MeshMerge (merged meshes), so one material can draw many colours in a
// single draw call. Vertex alpha < 1 marks bevelled edges (MeshGen.rounded_box / lathe / extrude).
//
// Every finish (Mats.FINISHES) is this one shader with different parameters (no extra variant):
//  * relief: procedural surface relief as an analytic normal perturbation (orange peel on moulded
//    plastic, brush strokes on painted wood, brushed metal, pebbled rubber, plush fibres, waxy flow)
//  * wear on the bevel edges: stress-whitened scuffs (plastic), paint chips revealing the wood
//    under-layer (painted furniture), polished edges (metal)
//  * fingerprints + oily smudges and fine scratches in the roughness: they show in the highlights
//  * dust on up-facing surfaces, grime and scuffs where things touch the floor
// All detail is object-space procedural and band-limited by the pixel footprint: sharp at 2-5 cm,
// no aliasing far away. LOW (quality 0, Mats.toy_shader) keeps only the bevel and the floor grime.

#include "res://src/core/shaders/tex_common.gdshaderinc"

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
// --- detail & wear (tex pass) ---
// relief = two octaves of analytic value noise; finishes differ only by these numbers (Mats.FINISHES):
// orange peel, brush strokes (anisotropic, along y on sides / x on tops), brushed metal, pebbled
// rubber, plush fibres, waxy flow. Kept as data, not branches: shader code size = driver memory.
uniform vec3 relief_freq = vec3(7.0);
uniform bool relief_aniso = false;
uniform float relief_oct = 3.3;
uniform float relief_amount : hint_range(0.0, 3.0) = 0.0;
uniform float relief_amp = 0.003;
uniform float relief_amp2 = 0.5;
uniform float relief_rough = 0.0;
uniform float relief_tone = 0.0;
uniform int wear_mode = 0; // 0 whitened scuffs (plastic), 1 paint chips (reveal wear_color), 2 polished (metal)
uniform float wear_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 wear_color : source_color = vec4(0.8, 0.66, 0.48, 1.0);
uniform float smudge_amount : hint_range(0.0, 1.0) = 0.0;
uniform float scratch_amount : hint_range(0.0, 1.0) = 0.0;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.0;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.0;
uniform float sheen_amount : hint_range(0.0, 1.0) = 0.0;
instance uniform vec4 tint = vec4(1.0);

varying vec3 opos;
varying vec3 onrm;
varying vec4 vcol;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	opos = VERTEX;
	onrm = NORMAL;
	vcol = vec4(srgb_to_linear(COLOR.rgb * tint.rgb), COLOR.a);
}

void fragment() {
	vec3 base = albedo.rgb * vcol.rgb;
	float edge = clamp(1.0 - vcol.a, 0.0, 1.0);
	// bevels: a touch lighter and glossier (light catching the rounded mould edge)
	base = mix(base, min(base * 1.35 + vec3(0.025), vec3(1.0)), edge * edge_highlight * 2.5);
	float rough = roughness - edge * 0.12;
	float clear = clearcoat_amount;
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float ground = (1.0 - smoothstep(0.0, 2.4, wpos.y)) * grime_amount;
#ifndef LOW
	vec3 on = normalize(onrm);
	float fw = max(length(fwidth(opos)), 1e-5);
	// four shared noise fields, reused by every layer below (keeps the compiled shader small)
	float n1 = th_vnoise(opos * micro_scale);
	float n2 = th_vnoise(opos * micro_scale * 3.7);
	float nl = th_vnoise(opos * 0.6 + 11.0);
	float nm = th_vnoise(opos * 2.6 + 7.0);
	// mould micro texture + slow colour mottling (plastic is never perfectly even)
	float n = n1 * 0.65 + n2 * 0.35;
	rough += micro_strength * 0.16 * (n - 0.5);
	base *= (1.0 - micro_strength * 0.05 * (n - 0.5)) * (1.0 + (nl - 0.5) * 0.08 * micro_strength);
	vec3 grad = vec3(0.0);
	float rfmax = max(relief_freq.x, max(relief_freq.y, relief_freq.z));
	// far away every relief octave is already faded out (th_band): skip the noise entirely there
	if (relief_amount > 0.0 && rfmax * fw < 0.42) {
		vec3 sv = relief_aniso ? mix(relief_freq, relief_freq.yxz, smoothstep(0.55, 0.8, abs(on.y))) : relief_freq;
		float fmax = max(sv.x, max(sv.y, sv.z));
		vec4 a = th_vnoised(opos * sv);
		vec4 b = th_vnoised(opos * sv * relief_oct + 3.1);
		float b1 = th_band(fmax, fw);
		float b2 = th_band(fmax * relief_oct, fw);
		grad = (a.yzw * sv * b1 + b.yzw * sv * (relief_oct * relief_amp2) * b2) * (relief_amp * relief_amount);
		float streak = (a.x - 0.5) * b1 + (b.x - 0.5) * 0.6 * b2;
		rough += streak * relief_rough;
		base *= 1.0 + streak * relief_tone;
	}
	// --- edge wear, in zones (handled corners, the side that gets bumped) ---
	if (wear_amount > 0.0) {
		float wn1 = nm * 0.55 + n2 * 0.3 + n1 * 0.15;
		float wmask = clamp(edge * 1.35, 0.0, 1.0) * wear_amount * (0.35 + 0.65 * smoothstep(0.35, 0.75, nl));
		float scuff = smoothstep(0.45, 0.95, wn1 + wmask * 0.55) * wmask;
		if (wear_mode == 1) {
			float cv = wmask - (1.0 - wn1) * 1.45;
			float chip = smoothstep(0.0, 0.03, cv);
			float rim = smoothstep(-0.05, 0.0, cv) * (1.0 - chip);
			base = mix(base * mix(1.0, 0.86, rim), base * 1.06 + 0.015, scuff * (1.0 - chip));
			base = mix(base, wear_color.rgb * (0.8 + 0.35 * wn1), chip);
			rough = mix(rough, 0.72, chip);
			clear *= 1.0 - chip;
		} else {
			float polish = wear_mode == 2 ? 1.0 : 0.0;
			base = mix(base, mix(min(base * 1.22 + vec3(0.05), vec3(1.0)), base * 1.18, polish), scuff * mix(0.75, 1.0, polish));
			rough = mix(rough, mix(min(rough + 0.28, 0.9), rough * 0.45, polish), scuff);
			clear *= 1.0 - scuff * 0.6 * (1.0 - polish);
		}
	}
	// --- fingerprints + oily smudges, fine scratches (both live in the highlights) ---
	if (smudge_amount > 0.0) {
		vec2 pr = fw < 0.08 ? th_print(opos, on, fw) * vec2(1.0 - smoothstep(0.05, 0.08, fw), 1.0) : vec2(0.0);
		float s = clamp(max(smoothstep(0.62, 0.9, 1.0 - nl) * 0.5, pr.x * (0.3 + 0.7 * pr.y)), 0.0, 1.0) * smudge_amount;
		rough = mix(rough, 0.55, s);
		base *= 1.0 - s * 0.05;
		clear *= 1.0 - s * 0.7;
	}
	if (scratch_amount > 0.0 && fw < 0.04) {
		float sc = th_scratch(opos, on, fw, 1.1) + th_scratch(opos * 1.3 + 0.53, on, fw, 0.75) * 0.8;
		sc = clamp(sc, 0.0, 1.0) * scratch_amount * (1.0 - smoothstep(0.025, 0.04, fw));
		rough = mix(rough, min(rough + 0.45, 1.0), sc);
		base = mix(base, min(base * 1.3 + vec3(0.06), vec3(1.0)), sc * 0.6);
		clear *= 1.0 - sc * 0.5;
	}
	// --- dust on top surfaces (cleaner on rubbed edges), grime where it meets the floor ---
	float dust = smoothstep(0.4, 0.95, wn.y) * smoothstep(0.3, 0.85, nm * 0.6 + n2 * 0.4) * dust_amount * (1.0 - edge * 0.8);
	float g = max(ground * (0.45 + 0.55 * (nm * 0.6 + n1 * 0.4)), (1.0 - smoothstep(-0.9, -0.45, wn.y)) * grime_amount * 0.55 * nm);
	base = mix(base, vec3(0.5, 0.48, 0.45) * 0.8 + base * 0.35, dust * 0.34) * (1.0 - g * 0.42);
	rough = mix(mix(rough, 0.88, dust * 0.8), 0.82, g * 0.6);
	clear *= (1.0 - dust) * (1.0 - g * 0.5);
	// --- soft sheen (plush fibres, waxy polyethylene): darker core, light-catching grazing angles ---
	if (sheen_amount > 0.0) {
		float fr = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
		base = mix(base * (1.0 - 0.18 * sheen_amount), min(base * 1.25 + vec3(0.03), vec3(1.0)), fr * sheen_amount);
	}
	if (dot(grad, grad) > 0.0) {
		NORMAL = th_perturb(NORMAL, grad, mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX);
	}
#else
	// (+ faces that look down sit in their own shade: the Mobile renderer has no SSAO)
	base *= (1.0 - ground * 0.25) * (1.0 - 0.28 * (1.0 - smoothstep(-0.9, -0.25, wn.y)));
	rough = mix(rough, 0.8, ground * 0.5);
#endif
	float spec = specular_amount;
#ifdef MOBILE
	// Mobile renderer: probe reflections are blurred and strong (see surface.gdshader): on plastic they read
	// as a grey glowing outline around every toy. Damp the non-metal reflection towards grazing angles.
	float gz = mix(mix(0.3, 1.0, smoothstep(0.0, 0.45, dot(NORMAL, VIEW))), 1.0, metallic_amount);
	clear *= gz;
	spec *= mix(0.6, 1.0, gz);
#endif
	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metallic_amount;
	SPECULAR = spec;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
#ifdef MOBILE
	RIM = rim_amount * 0.6;
#else
	RIM = rim_amount;
#endif
	RIM_TINT = rim_tint_amount;
	BACKLIGHT = base * backlight_amount;
}

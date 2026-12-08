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
uniform int relief = 0; // 0 moulded, 1 brushed paint, 2 brushed metal, 3 pebbled rubber, 4 plush fibre, 5 waxy
uniform float relief_amount : hint_range(0.0, 3.0) = 0.0;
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
	float ground = (1.0 - smoothstep(0.0, 1.6, wpos.y)) * grime_amount;
#ifndef LOW
	vec3 on = normalize(onrm);
	float fw = max(length(fwidth(opos)), 1e-5);
	vec3 grad = vec3(0.0);
	// mould micro texture + slow colour mottling (plastic is never perfectly even)
	float n = th_vnoise(opos * micro_scale) * 0.65 + th_vnoise(opos * micro_scale * 3.7) * 0.35;
	rough += micro_strength * 0.16 * (n - 0.5);
	base *= 1.0 - micro_strength * 0.05 * (n - 0.5);
	float mott = th_vnoise(opos * 0.6 + 11.0);
	base *= 1.0 + (mott - 0.5) * 0.08 * micro_strength;
	// --- relief ---
	if (relief_amount > 0.0) {
		if (relief == 0) {
			vec4 a = th_vnoised(opos * 7.0);
			vec4 b = th_vnoised(opos * 23.0 + 3.1);
			grad += a.yzw * 0.022 * th_band(7.0, fw) + b.yzw * 0.012 * th_band(23.0, fw);
		} else if (relief == 1 || relief == 2) {
			float fine = relief == 1 ? 11.0 : 48.0;
			float lng = relief == 1 ? 0.7 : 1.4;
			float top = smoothstep(0.55, 0.8, abs(on.y));
			vec3 sv = mix(vec3(fine, lng, fine), vec3(lng, fine, fine), top);
			vec4 a = th_vnoised(opos * sv);
			vec4 b = th_vnoised(opos * sv * 2.7 + 5.3);
			float bd = th_band(fine, fw);
			float bd2 = th_band(fine * 2.7, fw);
			grad += (a.yzw * sv * (relief == 1 ? 0.0045 : 0.0012) * bd + b.yzw * sv * 2.7 * (relief == 1 ? 0.0014 : 0.0006) * bd2);
			float streak = (a.x - 0.5) * bd + (b.x - 0.5) * 0.6 * bd2;
			rough += streak * (relief == 2 ? 0.3 : 0.1);
			base *= 1.0 + streak * (relief == 2 ? 0.1 : 0.05);
		} else if (relief == 3) {
			vec4 a = th_vnoised(opos * 32.0);
			grad += a.yzw * 0.03 * th_band(32.0, fw);
			rough += (a.x - 0.5) * 0.12;
		} else if (relief == 4) {
			vec4 a = th_vnoised(opos * vec3(26.0, 18.0, 26.0));
			vec4 b = th_vnoised(opos * 75.0 + 1.7);
			float b1 = th_band(26.0, fw);
			float b2 = th_band(75.0, fw);
			grad += a.yzw * 0.05 * b1 + b.yzw * 0.025 * b2;
			base *= 0.86 + 0.28 * mix(0.5, a.x * 0.6 + b.x * 0.4, max(b1, 0.3));
		} else {
			vec4 a = th_vnoised(opos * 2.5);
			grad += a.yzw * 0.03;
		}
		grad *= relief_amount;
	}
	// --- edge wear ---
	if (wear_amount > 0.0) {
		float wn1 = th_vnoise(opos * 4.0) * 0.55 + th_vnoise(opos * 15.0) * 0.3 + th_vnoise(opos * 47.0) * 0.15;
		// wear comes in zones (handled corners, the side that gets bumped), not evenly on every edge
		float zone = smoothstep(0.35, 0.75, th_vnoise(opos * 0.32 + 4.1));
		float wmask = clamp(edge * 1.35, 0.0, 1.0) * wear_amount * (0.35 + 0.65 * zone);
		float scuff = smoothstep(0.45, 0.95, wn1 + wmask * 0.55) * wmask;
		if (wear_mode == 1) {
			float cv = wmask - (1.0 - wn1) * 1.45;
			float chip = smoothstep(0.0, 0.03, cv);
			float rim = smoothstep(-0.05, 0.0, cv) * (1.0 - chip);
			base = mix(base, base * 1.06 + 0.015, scuff * (1.0 - chip));
			base = mix(base, base * 0.82, rim * 0.5);
			base = mix(base, wear_color.rgb * (0.8 + 0.35 * wn1), chip);
			rough = mix(rough, 0.72, chip);
			clear *= 1.0 - chip;
		} else if (wear_mode == 2) {
			base = mix(base, base * 1.18, scuff);
			rough = mix(rough, rough * 0.45, scuff);
		} else {
			base = mix(base, min(base * 1.22 + vec3(0.05), vec3(1.0)), scuff * 0.75);
			rough = mix(rough, min(rough + 0.28, 0.9), scuff);
			clear *= 1.0 - scuff * 0.6;
		}
	}
	// --- fingerprints, oily smudges ---
	if (smudge_amount > 0.0) {
		float blot = smoothstep(0.58, 0.88, th_vnoise(opos * 1.2 + 3.7)) * 0.5;
		vec2 pr = th_print(opos, on, fw);
		float s = clamp(max(blot, pr.x * (0.3 + 0.7 * pr.y)), 0.0, 1.0) * smudge_amount;
		rough = mix(rough, 0.55, s);
		base *= 1.0 - s * 0.05;
		clear *= 1.0 - s * 0.7;
	}
	// --- fine scratches (catch the highlights) ---
	if (scratch_amount > 0.0) {
		float sc = th_scratch(opos, on, fw, 1.1) + th_scratch(opos + 0.29, on, fw, 0.7) * 0.8 + th_scratch(opos * 1.3 + 0.53, on, fw, 1.6) * 0.7;
		sc = clamp(sc, 0.0, 1.0) * scratch_amount;
		rough = mix(rough, min(rough + 0.45, 1.0), sc);
		base = mix(base, min(base * 1.3 + vec3(0.06), vec3(1.0)), sc * 0.6);
		clear *= 1.0 - sc * 0.5;
	}
	// --- dust on top surfaces (cleaner on the rubbed edges) ---
	if (dust_amount > 0.0) {
		float up = smoothstep(0.4, 0.95, wn.y);
		float dn = th_vnoise(opos * 2.3 + 7.0) * 0.6 + th_vnoise(opos * 11.0) * 0.4;
		float dust = up * smoothstep(0.3, 0.85, dn) * dust_amount * (1.0 - edge * 0.8);
		base = mix(base, vec3(0.52, 0.5, 0.47) + base * 0.25, dust * 0.3);
		rough = mix(rough, 0.88, dust * 0.8);
		clear *= 1.0 - dust;
	}
	// --- floor contact: grime + scuffs on the lowest few cm and on down-facing faces ---
	if (grime_amount > 0.0) {
		float gn = th_vnoise(opos * 3.0 + 1.3) * 0.6 + th_vnoise(opos * 13.0) * 0.4;
		float g = ground * (0.45 + 0.55 * gn);
		g = max(g, smoothstep(-0.45, -0.9, wn.y) * grime_amount * 0.55 * gn);
		base *= 1.0 - g * 0.32;
		rough = mix(rough, 0.82, g * 0.6);
		clear *= 1.0 - g * 0.5;
	}
	// --- soft sheen (plush fibres, waxy polyethylene): darker core, light-catching grazing angles ---
	if (sheen_amount > 0.0) {
		float nv = clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float fr = pow(1.0 - nv, 2.5);
		base = mix(base * (1.0 - 0.18 * sheen_amount), min(base * 1.25 + vec3(0.03), vec3(1.0)), fr * sheen_amount);
	}
	if (relief_amount > 0.0) {
		NORMAL = th_perturb(NORMAL, grad, mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX);
	}
#else
	base *= 1.0 - ground * 0.25;
	rough = mix(rough, 0.8, ground * 0.5);
#endif
	ALBEDO = base;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = metallic_amount;
	SPECULAR = specular_amount;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	RIM = rim_amount;
	RIM_TINT = rim_tint_amount;
	BACKLIGHT = base * backlight_amount;
}

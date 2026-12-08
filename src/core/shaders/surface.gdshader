shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;
// Unified textured surface: room floors, wood furniture, fabrics, printed paper (posters, books,
// labels) and the material library (tiles, stone, brick, carpet, leather, steel, enamel...).
// ONE shader variant for all of them (see docs/PERFORMANCE.md: each variant costs ~40 MB on High);
// looks differ by uniforms only. Presets live in Mats.surface() / Mats.SURFACES (docs/ART.md).
//
// Layers (each skipped when its amount / mode is 0):
//  * base: tint x optional albedo map (triplanar, planar top, fitted print, or mesh UV), with
//    saturation/contrast control so CC0 photo textures sit in the cartoon palette;
//    floors with plank rows shuffle each row (random source row + slide): no visible tiling
//  * normal + roughness maps (triplanar whiteout blend, or planar), no mesh tangents needed
//  * pattern: square / hex / checker tiles, running bond (brick, subway), planks: grout, bevels,
//    per-tile colour jitter (procedural: crisp at any distance)
//  * stone: marble veins, granite / terrazzo flecks, linoleum mottle
//  * relief: glaze waviness, brushed metal, leather grain, carpet pile, plaster stipple, paper
//    fibre, wood pores, woven threads (analytic, band-limited normal perturbation)
//  * wear & dirt: worn bevel edges (MeshGen vertex alpha), dust on tops, floor-contact grime,
//    dust along the walls / in the corners of a room, scuff marks and traffic wear on floors
// LOW (quality 0, Mats.low_variant) keeps maps + patterns and drops the procedural noise layers.

#include "res://src/core/shaders/tex_common.gdshaderinc"

uniform int kind = 0; // 0 surface, 1 fabric, 2 print (mesh UV)
uniform bool world_space = false;
uniform bool planar = false;
uniform float blend_sharpness = 4.0;
// base colour
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 tint2 : source_color = vec4(1.0);
uniform vec4 tint3 : source_color = vec4(0.25, 0.25, 0.25, 1.0);
uniform bool use_albedo = false;
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float albedo_scale = 0.05;
uniform vec2 fit_plane = vec2(0.0);
uniform float tex_saturation = 1.0;
uniform float tex_contrast = 1.0;
// normal + roughness maps
uniform bool use_normal = false;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform bool use_rough = false;
uniform sampler2D rough_tex : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float map_scale = 0.05;
uniform float normal_strength = 1.0;
uniform float plank_rows = 0.0;
uniform float plank_row_phase = 0.0;
// pattern (on the dominant-axis plane)
uniform int pattern = 0; // 0 none, 1 square tiles, 2 hex tiles, 3 checker tiles, 4 running bond, 5 planks
uniform vec2 pattern_size = vec2(4.0, 4.0);
uniform float grout_width = 0.2;
uniform float tile_bevel = 0.25;
uniform float tile_jitter = 0.06;
// stone / fleck layer
uniform int stone = 0; // 0 none, 1 marble veins, 2 granite flecks, 3 terrazzo chips, 4 linoleum mottle
uniform float stone_scale = 1.0;
uniform float stone_amount = 1.0;
// micro relief
uniform int relief = 0; // 0 none, 1 glaze, 2 brushed metal, 3 leather, 4 carpet pile, 5 plaster, 6 paper, 7 wood pores, 8 weave
uniform float relief_amount = 1.0;
uniform float relief_scale = 1.0;
// finish
uniform float roughness_value : hint_range(0.0, 1.0) = 0.8;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float specular_value : hint_range(0.0, 1.0) = 0.5;
uniform float clearcoat_value : hint_range(0.0, 1.0) = 0.0;
uniform float clearcoat_rough : hint_range(0.0, 1.0) = 0.2;
uniform float sheen : hint_range(0.0, 1.0) = 0.0;
uniform float sheen_tint : hint_range(0.0, 1.0) = 0.8;
// wear & dirt
uniform float wear_amount : hint_range(0.0, 1.0) = 0.0;
uniform float dust_amount : hint_range(0.0, 1.0) = 0.0;
uniform float grime_amount : hint_range(0.0, 1.0) = 0.0;
uniform float crease_darken : hint_range(0.0, 1.0) = 0.0;
uniform float scuff_amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 room_rect = vec4(0.0); // world xmin, zmin, xmax, zmax: dust along the walls (0 = off)

varying vec3 spos;   // mapping space position (object or world)
varying vec3 snrm;   // mapping space normal
varying float vedge; // MeshGen bevel mask (vertex alpha)

void vertex() {
	if (world_space) {
		spos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
		snrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	} else {
		spos = VERTEX;
		snrm = NORMAL;
	}
	vedge = clamp(1.0 - COLOR.a, 0.0, 1.0);
}

vec3 grade(vec3 c) {
	float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
	c = mix(vec3(l), c, tex_saturation);
	return max((c - 0.18) * tex_contrast + 0.18, vec3(0.0));
}

// Row-shuffled UV for plank floors: each world row of planks samples a random texture row, slid by a
// random amount, so a 1.3 m texture never repeats visibly. Returns the source UV (use textureGrad
// with the derivatives of the continuous `uv`).
vec2 plank_uv(vec2 uv) {
	float rv = uv.y * plank_rows - plank_row_phase;
	float r = floor(rv);
	vec2 h = th_hash22(vec2(r, 17.0));
	float src_row = floor(h.x * plank_rows);
	return vec2(uv.x + h.y * 7.31, (src_row + fract(rv) + plank_row_phase) / plank_rows);
}

vec3 unpack_n(vec4 t) {
	vec2 xy = t.rg * 2.0 - 1.0;
	return vec3(xy, sqrt(max(1.0 - dot(xy, xy), 0.0)));
}

// Pattern edge distance (units) on the 2D plane: x = distance to the nearest joint, yzw = cell id + parity.
vec4 pattern_eval(vec2 uv) {
	if (pattern == 2) {
		vec4 hx = th_hex(uv, pattern_size.x);
		return vec4(hx.x, hx.zw, 0.0);
	}
	vec2 q = uv / pattern_size;
	float row = floor(q.y);
	if (pattern == 5) {
		q.x += th_hash21(vec2(row, 3.0)); // planks: random end joints per row
	} else if (pattern == 4) {
		q.x += 0.5 * row;
	}
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	vec2 d = (0.5 - abs(f)) * pattern_size;
	float par = mod(id.x + id.y, 2.0);
	return vec4(min(d.x, d.y), id, par);
}

void fragment() {
	vec3 n = normalize(snrm);
	vec3 p = spos;
	float fw = max(length(fwidth(p)), 1e-5);
	vec3 an = abs(n);
	// dominant-axis 2D frame (patterns, planar maps, procedural 2D detail)
	vec2 uv2;
	vec3 ta;
	vec3 ba;
	if (planar || (an.y >= an.x && an.y >= an.z)) {
		uv2 = vec2(p.x, -p.z);
		ta = vec3(1.0, 0.0, 0.0);
		ba = vec3(0.0, 0.0, -1.0);
	} else if (an.x >= an.z) {
		uv2 = vec2(p.z * sign(n.x), p.y);
		ta = vec3(0.0, 0.0, sign(n.x));
		ba = vec3(0.0, 1.0, 0.0);
	} else {
		uv2 = vec2(-p.x * sign(n.z), p.y);
		ta = vec3(-sign(n.z), 0.0, 0.0);
		ba = vec3(0.0, 1.0, 0.0);
	}
	vec3 w = pow(an, vec3(blend_sharpness));
	w /= max(dot(w, vec3(1.0)), 1e-4);

	// ---------- base colour ----------
	vec3 col = tint.rgb;
	if (use_albedo) {
		vec3 tex;
		if (kind == 2) {
			tex = texture(albedo_tex, UV).rgb;
		} else if (fit_plane.x > 0.0) {
			tex = texture(albedo_tex, vec2(p.x / fit_plane.x + 0.5, p.z / fit_plane.y + 0.5)).rgb;
		} else if (planar) {
			vec2 u = uv2 * albedo_scale;
			if (plank_rows > 0.0) {
				tex = textureGrad(albedo_tex, plank_uv(u), dFdx(u), dFdy(u)).rgb;
			} else {
				tex = texture(albedo_tex, u).rgb;
			}
		} else {
			vec3 q = p * albedo_scale;
			tex = texture(albedo_tex, q.zy).rgb * w.x + texture(albedo_tex, q.xz).rgb * w.y + texture(albedo_tex, q.xy).rgb * w.z;
		}
		col *= grade(tex);
	}
	float rough = roughness_value;
	float clear = clearcoat_value;
	float metal = metallic_value;
	// ---------- normal + roughness maps ----------
	vec3 nmap = n;
	if (use_normal || use_rough) {
		vec3 q = p * map_scale;
		if (planar) {
			vec2 u = uv2 * map_scale;
			vec2 su = plank_rows > 0.0 ? plank_uv(u) : u;
			vec2 dx = dFdx(u);
			vec2 dy = dFdy(u);
			if (use_normal) {
				vec3 t = unpack_n(textureGrad(normal_tex, su, dx, dy));
				t.xy *= normal_strength;
				nmap = normalize(ta * t.x + ba * t.y + n * t.z);
			}
			if (use_rough) {
				rough *= textureGrad(rough_tex, su, dx, dy).r;
			}
		} else {
			if (use_normal) {
				vec3 tx = unpack_n(texture(normal_tex, q.zy));
				vec3 ty = unpack_n(texture(normal_tex, q.xz));
				vec3 tz = unpack_n(texture(normal_tex, q.xy));
				tx.xy *= normal_strength;
				ty.xy *= normal_strength;
				tz.xy *= normal_strength;
				// whiteout blend (Ben Golus, "Normal Mapping for a Triplanar Shader")
				tx = vec3(tx.xy + n.zy, abs(tx.z) * n.x);
				ty = vec3(ty.xy + n.xz, abs(ty.z) * n.y);
				tz = vec3(tz.xy + n.xy, abs(tz.z) * n.z);
				nmap = normalize(tx.zyx * w.x + ty.xzy * w.y + tz.xyz * w.z);
			}
			if (use_rough) {
				rough *= texture(rough_tex, q.zy).r * w.x + texture(rough_tex, q.xz).r * w.y + texture(rough_tex, q.xy).r * w.z;
			}
		}
	}
	vec3 grad = vec3(0.0);
	// ---------- pattern: tiles, bricks, planks ----------
	if (pattern > 0) {
		vec4 pe = pattern_eval(uv2);
		float eps = max(fw * 0.5, 0.002);
		float ex = pattern_eval(uv2 + vec2(eps, 0.0)).x;
		float ey = pattern_eval(uv2 + vec2(0.0, eps)).x;
		vec2 eg = vec2(ex - pe.x, ey - pe.x) / eps;
		float gw = grout_width * 0.5;
		float aa = fw * 0.75;
		float grout = 1.0 - smoothstep(gw - aa, gw + aa, pe.x);
		float hcell = th_hash21(pe.yz + 0.37);
		vec3 tile_col = col;
		if (pattern == 3) {
			tile_col = mix(col, tint2.rgb, pe.w);
		}
		tile_col *= 1.0 + (hcell - 0.5) * 2.0 * tile_jitter;
		col = mix(tile_col, tint3.rgb, grout);
		// rounded tile edge: height rises over tile_bevel from the joint
		float bev = clamp((pe.x - gw) / max(tile_bevel, 1e-3), 0.0, 1.0);
		float dh = (1.0 - grout) * (bev < 1.0 ? (1.0 - bev) * 2.0 : 0.0) * 0.6;
		vec2 g2 = eg * dh;
		grad += ta * g2.x + ba * g2.y;
		rough = mix(rough, 0.9, grout);
		clear *= 1.0 - grout;
		// slight per-tile tilt (hand-laid tiles catch the light differently)
		vec2 tilt = (th_hash22(pe.yz + 9.1) - 0.5) * 0.03 * (1.0 - grout);
		grad += ta * tilt.x + ba * tilt.y;
	}
#ifndef LOW
	// ---------- stone & flecks ----------
	if (stone > 0) {
		vec3 sp = p * stone_scale;
		if (stone == 1) {
			// marble: two families of warped veins over soft clouding
			float warp = th_vnoise(sp * 0.5) * 1.6 + th_vnoise(sp * 1.7) * 0.6 + th_vnoise(sp * 5.0) * 0.15;
			float v = abs(sin((sp.x * 0.8 + sp.y * 0.5 + sp.z * 0.35) * 1.7 + warp * 3.2));
			float vein = 1.0 - smoothstep(0.0, 0.05 + 0.12 * th_vnoise(sp * 0.9), v);
			float v2 = abs(sin((sp.z * 1.1 - sp.x * 0.7 + sp.y * 0.3) * 3.1 + warp * 5.0));
			float fine = (1.0 - smoothstep(0.0, 0.04, v2)) * smoothstep(0.35, 0.7, th_vnoise(sp * 1.3 + 9.0));
			float cloud = th_vnoise(sp * 0.7 + 3.0);
			col *= 0.93 + 0.1 * cloud;
			col = mix(col, tint2.rgb, clamp(vein * 0.8 + fine * 0.55 * th_band(3.0, fw * stone_scale), 0.0, 1.0) * stone_amount);
		} else if (stone == 2) {
			// granite: dense light + dark grains (fades to their average far away)
			float a = th_vnoise(sp * 42.0);
			float b = th_vnoise(sp * 50.0 + 7.7);
			float c = th_vnoise(sp * 9.0 + 3.1);
			float vis = th_band(50.0, fw * stone_scale);
			float light = smoothstep(0.66, 0.72, a);
			float dark = smoothstep(0.63, 0.7, b);
			vec3 speck = mix(mix(col * (0.8 + 0.4 * c), tint2.rgb * (0.85 + 0.3 * c), light), tint3.rgb, dark * (1.0 - light));
			vec3 avg = col * 0.6 + tint2.rgb * 0.22 + tint3.rgb * 0.18;
			col = mix(avg, speck, vis);
		} else if (stone == 3) {
			// terrazzo: angular marble chips, two sizes, muted colours
			vec3 chipc = col;
			float vis = 0.0;
			for (int l = 0; l < 2; l++) {
				float cs = l == 0 ? 0.42 : 0.19;
				vec3 cell = floor(sp / cs + float(l) * 0.37);
				vec3 h = th_hash33(cell + float(l) * 13.0);
				vec3 c = (cell - float(l) * 0.37 + 0.25 + 0.5 * th_hash33(cell + 3.3)) * cs;
				vec3 d = sp - c;
				float r = cs * (0.16 + 0.2 * h.z);
				float dist = mix(length(d), max(max(abs(d.x), abs(d.y)), abs(d.z)) * 1.2, 0.65);
				float ch = (1.0 - smoothstep(r - fw * stone_scale, r + fw * stone_scale, dist)) * step(0.25, h.y);
				vec3 cc = h.x < 0.3 ? tint2.rgb : (h.x < 0.6 ? tint3.rgb : (h.x < 0.8 ? vec3(0.95, 0.94, 0.9) : vec3(0.35, 0.34, 0.33)));
				cc = mix(cc, vec3(dot(cc, vec3(0.33))), 0.25) * (0.85 + 0.3 * h.y);
				chipc = mix(chipc, cc, ch);
				vis = max(vis, th_band(1.0 / cs, fw * stone_scale));
			}
			vec3 avg = col * 0.75 + (tint2.rgb + tint3.rgb) * 0.125;
			col = mix(avg, chipc, vis);
		} else {
			float m = th_vnoise(sp * 0.8) * 0.6 + th_vnoise(sp * 3.1) * 0.4;
			col = mix(col, tint2.rgb, smoothstep(0.45, 0.75, m) * 0.5 * stone_amount);
			float sp2 = th_vnoise(sp * 14.0);
			col *= 0.96 + 0.08 * mix(0.5, sp2, th_band(14.0, fw));
		}
	}
	// ---------- micro relief ----------
	if (relief > 0 && relief_amount > 0.0) {
		vec3 rp = p * relief_scale;
		float rfw = fw * relief_scale;
		if (relief == 1) {
			vec4 a = th_vnoised(rp * 1.6);
			vec4 b = th_vnoised(rp * 6.0 + 2.0);
			grad += (a.yzw * 0.03 + b.yzw * 0.012 * th_band(6.0, rfw)) * relief_scale;
		} else if (relief == 2) {
			float top = smoothstep(0.55, 0.8, an.y);
			vec3 sv = mix(vec3(55.0, 1.2, 55.0), vec3(1.2, 55.0, 55.0), top);
			vec4 a = th_vnoised(rp * sv);
			vec4 b = th_vnoised(rp * sv * 0.3 + 2.0);
			float bd = th_band(55.0, rfw);
			float bd2 = th_band(16.5, rfw);
			grad += (a.yzw * sv * 0.0006 * bd + b.yzw * sv * 0.3 * 0.0005 * bd2) * relief_scale;
			float streak = (a.x - 0.5) * bd + (b.x - 0.5) * 0.5 * bd2;
			rough += streak * 0.18;
			col *= 1.0 + streak * 0.06;
		} else if (relief == 3) {
			// leather: wrinkled cells (two octaves) + fine pores
			vec4 a = th_vnoised(rp * 9.0);
			vec4 b = th_vnoised(rp * 26.0 + 1.3);
			float cell = abs(a.x - 0.5) * 2.0;
			grad += (a.yzw * sign(a.x - 0.5) * 0.06 * th_band(9.0, rfw) + b.yzw * 0.02 * th_band(26.0, rfw)) * relief_scale;
			col *= 0.92 + 0.12 * cell;
			rough += (0.5 - cell) * 0.12;
		} else if (relief == 4) {
			// carpet / pile: fibres, tufts and soft mottling (the last two survive at a distance)
			vec4 a = th_vnoised(rp * 40.0);
			vec4 b = th_vnoised(rp * 13.0 + 4.0);
			float m = th_vnoise(rp * 2.2 + 1.0);
			float b1 = th_band(40.0, rfw);
			float b2 = th_band(13.0, rfw);
			grad += (a.yzw * 0.06 * b1 + b.yzw * 0.06 * b2) * relief_scale;
			col *= (0.78 + 0.44 * mix(0.5, a.x, b1)) * (0.84 + 0.32 * mix(0.5, b.x, b2)) * (0.9 + 0.2 * m);
		} else if (relief == 5) {
			vec4 a = th_vnoised(rp * 3.5);
			vec4 b = th_vnoised(rp * 14.0 + 7.0);
			grad += (a.yzw * 0.02 + b.yzw * 0.012 * th_band(14.0, rfw)) * relief_scale;
			col *= 0.97 + 0.05 * a.x;
		} else if (relief == 6) {
			vec4 a = th_vnoised(rp * vec3(60.0, 22.0, 60.0));
			vec4 b = th_vnoised(rp * 9.0 + 5.0);
			float b1 = th_band(60.0, rfw);
			grad += (a.yzw * vec3(60.0, 22.0, 60.0) * 0.00035 * b1 + b.yzw * 0.006) * relief_scale;
			col *= 0.975 + 0.05 * mix(0.5, a.x, b1);
		} else if (relief == 7) {
			// open wood pores: short dark dashes along the grain (grain assumed along the 2D frame's y)
			vec2 pu = uv2 * relief_scale;
			float pore = th_vnoise2(pu * vec2(70.0, 9.0));
			float bd = th_band(70.0, rfw);
			float dash = smoothstep(0.72, 0.9, pore) * bd;
			col *= 1.0 - dash * 0.18;
			rough += dash * 0.15;
			float gr = th_vnoise2(pu * vec2(28.0, 2.0));
			col *= 0.97 + 0.06 * mix(0.5, gr, th_band(28.0, rfw));
		} else if (relief == 8) {
			// plain weave: warp and weft threads crossing (period ~0.9 mm at relief_scale 1)
			vec2 tu = uv2 * relief_scale / 0.032;
			vec2 id = floor(tu);
			vec2 f = fract(tu);
			float over = mod(id.x + id.y, 2.0);
			float s = over > 0.5 ? f.x : f.y;
			float h = sin(s * 3.14159);
			float dh = cos(s * 3.14159) * 3.14159 / 0.032 * 0.004;
			vec2 g2 = over > 0.5 ? vec2(dh, 0.0) : vec2(0.0, dh);
			float bd = th_band(1.0 / 0.032 * relief_scale, fw);
			grad += (ta * g2.x + ba * g2.y) * bd * relief_scale;
			col *= 1.0 - (1.0 - h) * 0.22 * bd;
		}
		grad *= relief_amount;
	}
	// ---------- wear & dirt ----------
	if (wear_amount > 0.0) {
		float zone = smoothstep(0.3, 0.7, th_vnoise(p * 0.3 + 2.0));
		float wn1 = th_vnoise(p * 4.0) * 0.6 + th_vnoise(p * 16.0) * 0.4;
		float wm = clamp(vedge * 1.4, 0.0, 1.0) * wear_amount * (0.4 + 0.6 * zone);
		float worn = smoothstep(0.45, 0.9, wn1 + wm * 0.6) * wm;
		col = mix(col, min(col * 1.25 + vec3(0.05), vec3(1.0)), worn * 0.7);
		rough = mix(rough, max(rough, 0.75), worn);
		clear *= 1.0 - worn;
	}
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (dust_amount > 0.0) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float up = smoothstep(0.5, 0.95, wn.y);
		float dn = th_vnoise(p * 1.9 + 7.0) * 0.6 + th_vnoise(p * 9.0) * 0.4;
		float dust = up * smoothstep(0.35, 0.85, dn) * dust_amount;
		col = mix(col, vec3(0.55, 0.53, 0.5) + col * 0.2, dust * 0.3);
		rough = mix(rough, 0.9, dust * 0.8);
		clear *= 1.0 - dust;
	}
	if (grime_amount > 0.0) {
		float g = (1.0 - smoothstep(0.0, 1.6, wpos.y)) * grime_amount * (0.5 + 0.5 * th_vnoise(p * 3.0));
		col *= 1.0 - g * 0.3;
		rough = mix(rough, 0.85, g * 0.5);
	}
	bool in_room = room_rect.z > room_rect.x;
	float rdx = min(wpos.x - room_rect.x, room_rect.z - wpos.x);
	float rdz = min(wpos.z - room_rect.y, room_rect.w - wpos.z);
	if (in_room) {
		// dust collects along the skirting and in the corners (and never gets vacuumed there)
		float dx = rdx;
		float dz = rdz;
		float wall = 1.0 - smoothstep(0.8, 3.6, min(dx, dz));
		float corner = (1.0 - smoothstep(0.0, 11.0, dx)) * (1.0 - smoothstep(0.0, 11.0, dz));
		float dn = th_vnoise(wpos * 1.3) * 0.6 + th_vnoise(wpos * 6.0) * 0.4;
		float fluff = th_vnoise(wpos * 23.0);
		float d = clamp(wall * (0.35 + 0.65 * dn) + corner * smoothstep(0.2, 0.65, dn), 0.0, 1.0) * step(0.7, n.y);
		d *= 0.75 + 0.25 * mix(0.5, fluff, th_band(23.0, fw));
		col = mix(col, vec3(0.56, 0.54, 0.5) + col * 0.2, d * 0.55);
		rough = mix(rough, 0.95, d * 0.8);
		clear *= 1.0 - d;
	}
	if (scuff_amount > 0.0) {
		// floor: rubber-sole / chair scuff marks (short dark arcs) + worn varnish in the busy middle
		vec2 sp = wpos.xz;
		vec2 cell = floor(sp / 9.0);
		vec2 h = th_hash22(cell);
		vec2 c = (cell + 0.25 + 0.5 * h) * 9.0;
		float ang = th_hash21(cell + 5.0) * 6.2832;
		vec2 dir = vec2(cos(ang), sin(ang));
		vec2 d = sp - c;
		float t = dot(d, dir);
		float r = 2.0 + 2.5 * h.x;
		float arc = abs(length(d + vec2(-dir.y, dir.x) * r) - r);
		float mark = (1.0 - smoothstep(0.02, 0.06 + fw, arc)) * (1.0 - smoothstep(0.6, 1.8, abs(t))) * step(0.55, h.y);
		float traffic = smoothstep(0.4, 0.8, th_vnoise(vec3(sp * 0.04, 1.0))) * (in_room ? smoothstep(6.0, 20.0, min(rdx, rdz)) : 1.0);
		float fine = th_scratch(vec3(sp.x, 0.0, sp.y), vec3(0.0, 1.0, 0.0), fw, 1.3) + th_scratch(vec3(sp.x, 0.0, sp.y) + 0.37, vec3(0.0, 1.0, 0.0), fw, 0.8);
		float s = clamp(mark * 0.8 + fine * 0.6, 0.0, 1.0) * scuff_amount * step(0.7, n.y);
		col = mix(col, col * 0.7, mark * scuff_amount * 0.6 * step(0.7, n.y));
		col *= 1.0 + fine * scuff_amount * 0.12 * step(0.7, n.y);
		rough = mix(rough, min(rough + 0.35, 1.0), s);
		rough = mix(rough, min(rough + 0.12, 1.0), traffic * scuff_amount);
		clear *= 1.0 - s;
	}
#endif
	// ---------- fabric folds ----------
	if (crease_darken > 0.0) {
		float m = max(an.x, max(an.y, an.z));
		col *= 1.0 - crease_darken * clamp((1.0 - m) * 3.0, 0.0, 1.0);
	}
	// ---------- output ----------
	vec3 nv = nmap;
	if (dot(grad, grad) > 0.0) {
		nv = normalize(nmap - (grad - dot(grad, nmap) * nmap));
	}
	mat3 to_view = world_space ? mat3(VIEW_MATRIX) : mat3(VIEW_MATRIX) * MODEL_NORMAL_MATRIX;
	if (use_normal || dot(grad, grad) > 0.0) {
		NORMAL = normalize(to_view * nv);
	}
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	METALLIC = metal;
	SPECULAR = specular_value;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	RIM = sheen;
	RIM_TINT = sheen_tint;
}

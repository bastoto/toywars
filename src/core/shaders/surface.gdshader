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

const float MOBILE_GRAZE = 0.08; // reflection kept at full grazing on the Mobile renderer (see fragment end)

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
// laminate: x position (texture u) of the one plank joint in each texture row -> crisp seams + board tones
uniform bool use_joint_table = false;
uniform float plank_joints[8];
uniform float seam_width = 0.06;
uniform float seam_dark = 0.45;
// close-range detail layer (tiled, grey 0.5 = neutral, fades out with distance and in the small mips)
uniform bool use_detail = false;
uniform sampler2D detail_tex : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_normal : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
uniform float detail_scale = 0.17;
uniform float detail_strength = 0.5;
uniform float detail_normal_strength = 0.6;
uniform vec2 detail_fade = vec2(12.0, 48.0);
// printed art: the print split in 2 x 2 quadrant textures (2048 max each) for a big fitted print (rug)
uniform bool fit_quads = false;
uniform sampler2D albedo_q1 : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D albedo_q2 : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D albedo_q3 : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float print_sharpen = 0.0; // unsharp mask when a print is magnified (flat cartoon art stays crisp)
// pattern (on the dominant-axis plane)
uniform int pattern = 0; // 0 none, 1 square tiles, 2 hex tiles, 3 checker tiles, 4 running bond, 5 planks
uniform vec2 pattern_size = vec2(4.0, 4.0);
uniform float grout_width = 0.2;
uniform float tile_bevel = 0.25;
uniform float tile_jitter = 0.06;
uniform float tile_bump = 0.6;
uniform bool grout_multiply = false; // grout = tint3 x colour (stitch lines on printed fabric) instead of a grout colour
// stone / fleck layer
uniform int stone = 0; // 0 none, 1 marble veins, 2 granite flecks, 3 terrazzo chips, 4 linoleum mottle
uniform float stone_scale = 1.0;
uniform float stone_amount = 1.0;
// micro relief
// relief 1 = generic two-octave analytic noise described by data (Mats.SURFACE_RELIEFS: glaze waviness,
// brushed metal, leather, carpet pile, plaster stipple, paper fibre); 7 = wood pores; 8 = woven threads
uniform int relief = 0;
uniform float relief_amount = 1.0;
uniform float relief_scale = 1.0;
uniform vec3 relief_freq = vec3(1.6);
uniform bool relief_aniso = false;
uniform bool relief_ridge = false;
uniform float relief_oct = 3.7;
uniform float relief_amp = 0.02;
uniform float relief_amp2 = 0.4;
uniform float relief_rough = 0.0;
uniform float relief_tone = 0.0;
uniform int grain_axis = 0;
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

// Per-board colour variation for shuffled plank rows: each row is cut into boards of random length
// (joints follow the texture's own, plus a few of ours), every board a slightly different tone.
vec3 plank_tint(vec2 uv) {
	float rv = uv.y * plank_rows - plank_row_phase;
	float r = floor(rv);
	float seg = floor(uv.x * 2.3 + th_hash21(vec2(r, 5.0)) * 4.0);
	vec2 h = th_hash22(vec2(r * 7.0 + seg, 31.0));
	return vec3(1.0 + (h.x - 0.5) * 0.22) * vec3(1.0, 1.0 - (h.y - 0.5) * 0.06, 1.0 - (h.y - 0.5) * 0.12);
}

#ifndef LOW
// Unsharp mask for magnified prints: when a texel covers more than a pixel, push the colour away from
// the next mip (a blurred copy). Edges of flat cartoon art stay crisp instead of going soft.
vec3 print_sharp(sampler2D t, vec2 uv, vec3 c) {
	vec2 ts = vec2(textureSize(t, 0));
	vec2 g = max(abs(dFdx(uv * ts)), abs(dFdy(uv * ts)));
	float tpp = max(g.x, g.y); // texels per pixel
	float mag = clamp(1.0 / max(tpp, 1e-4) - 1.0, 0.0, 2.0);
	if (mag <= 0.0) {
		return c;
	}
	vec3 blur = textureLod(t, uv, 1.2).rgb;
	return clamp(c + (c - blur) * print_sharpen * mag * 0.6, vec3(0.0), vec3(1.0));
}
#endif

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
	if (pattern == 5) {
		q.y += th_hash21(vec2(floor(q.x), 3.0)); // planks (long along y): random end joints per board line
	} else if (pattern == 4) {
		q.x += 0.5 * floor(q.y); // running bond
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
	vec2 seam_g = vec2(0.0); // laminate seam bevel gradient (uv2 frame)
	float seam = 0.0;
	if (use_albedo) {
		vec3 tex;
		if (kind == 2) {
			tex = texture(albedo_tex, UV).rgb;
#ifndef LOW
			if (print_sharpen > 0.0) {
				tex = print_sharp(albedo_tex, UV, tex);
			}
#endif
		} else if (fit_plane.x > 0.0) {
			vec2 fu = vec2(p.x / fit_plane.x + 0.5, p.z / fit_plane.y + 0.5);
			if (fit_quads) {
				vec2 q = fu * 2.0;
				vec2 qd = floor(clamp(q, vec2(0.0), vec2(1.999)));
				vec2 qu = q - qd;
				vec2 dx = dFdx(q);
				vec2 dy = dFdy(q);
				if (qd.y < 0.5) {
					tex = qd.x < 0.5 ? textureGrad(albedo_tex, qu, dx, dy).rgb : textureGrad(albedo_q1, qu, dx, dy).rgb;
				} else {
					tex = qd.x < 0.5 ? textureGrad(albedo_q2, qu, dx, dy).rgb : textureGrad(albedo_q3, qu, dx, dy).rgb;
				}
			} else {
				tex = texture(albedo_tex, fu).rgb;
#ifndef LOW
				if (print_sharpen > 0.0) {
					tex = print_sharp(albedo_tex, fu, tex);
				}
#endif
			}
		} else if (planar) {
			vec2 u = uv2 * albedo_scale;
			if (plank_rows > 0.0) {
				vec2 su = plank_uv(u);
				tex = textureGrad(albedo_tex, su, dFdx(u), dFdy(u)).rgb;
				if (use_joint_table) {
					// the texture's own joints, redrawn crisp: one joint per row + the row edges
					float rv = u.y * plank_rows - plank_row_phase;
					float fr = fract(rv);
					float sr = clamp(floor(su.y * plank_rows - plank_row_phase + 0.001), 0.0, plank_rows - 1.0);
					float t = su.x - plank_joints[int(sr)];
					float ft = fract(t);
					float tile_u = 1.0 / albedo_scale;
					float d_row = min(fr, 1.0 - fr) * tile_u / plank_rows;
					float d_joint = min(ft, 1.0 - ft) * tile_u;
					seam = 1.0 - smoothstep(seam_width * 0.5 - fw, seam_width * 0.5 + fw, min(d_row, d_joint));
					float bev = seam_width * 2.5;
					float sy = (1.0 - smoothstep(0.0, bev, d_row)) * (fr < 0.5 ? 1.0 : -1.0);
					float sx = (1.0 - smoothstep(0.0, bev, d_joint)) * (ft < 0.5 ? 1.0 : -1.0);
					seam_g = vec2(sx * step(d_joint, d_row), -sy * step(d_row, d_joint)) * 0.35;
					// board tone: one per board (row x joint segment), matching the photo's planks
					vec2 h = th_hash22(vec2(floor(rv), floor(t)) + 13.7);
					tex *= vec3(1.0 + (h.x - 0.5) * 0.2) * vec3(1.0, 1.0 - (h.y - 0.5) * 0.06, 1.0 - (h.y - 0.5) * 0.12);
				} else {
					tex *= plank_tint(u);
				}
			} else {
				tex = texture(albedo_tex, u).rgb;
			}
		} else {
			vec3 q = p * albedo_scale;
			vec3 ty = texture(albedo_tex, q.xz).rgb;
#ifndef LOW
			if (print_sharpen > 0.0 && w.y > 0.5) {
				ty = print_sharp(albedo_tex, q.xz, ty); // printed bedding: sharpen the top projection
			}
#endif
			tex = texture(albedo_tex, q.zy).rgb * w.x + ty * w.y + texture(albedo_tex, q.xy).rgb * w.z;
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
	// ---------- close-range detail layer (tiled, faded out with distance) ----------
	if (use_detail) {
		float fade = 1.0 - smoothstep(detail_fade.x, detail_fade.y, length(VERTEX));
		if (fade > 0.0) {
			vec2 du = (grain_axis == 1 ? uv2.yx : uv2) * detail_scale;
			float dt = texture(detail_tex, du).r;
			col *= 1.0 + (dt - 0.5) * 2.0 * detail_strength * fade;
			rough *= 1.0 - (dt - 0.5) * 0.4 * fade;
			vec3 dn = unpack_n(texture(detail_normal, du));
			vec2 dxy = (grain_axis == 1 ? dn.yx : dn.xy) * detail_normal_strength * fade;
			nmap = normalize(nmap + ta * dxy.x + ba * dxy.y);
		}
	}
	if (seam > 0.0 || dot(seam_g, seam_g) > 0.0) {
		col *= 1.0 - seam * seam_dark;
		rough = mix(rough, 0.95, seam);
		clear *= 1.0 - seam;
		grad += ta * seam_g.x + ba * seam_g.y;
	}
	// ---------- pattern: tiles, bricks, planks ----------
	if (pattern > 0) {
		vec4 pe = pattern_eval(uv2);
#ifndef LOW
		float eps = max(fw * 0.5, 0.002);
		float ex = pattern_eval(uv2 + vec2(eps, 0.0)).x;
		float ey = pattern_eval(uv2 + vec2(0.0, eps)).x;
		vec2 eg = vec2(ex - pe.x, ey - pe.x) / eps;
#else
		vec2 eg = vec2(0.0); // Low: flat tiles (grout colour only)
#endif
		float gw = grout_width * 0.5;
		float aa = fw * 0.75;
		float grout = 1.0 - smoothstep(gw - aa, gw + aa, pe.x);
		float hcell = th_hash21(pe.yz + 0.37);
		vec3 tile_col = col;
		if (pattern == 3) {
			tile_col = mix(col, tint2.rgb, pe.w);
		}
		tile_col *= 1.0 + (hcell - 0.5) * 2.0 * tile_jitter;
		col = mix(tile_col, grout_multiply ? tile_col * tint3.rgb : tint3.rgb, grout);
		// rounded tile edge (or a puffy quilted cell): height rises over tile_bevel from the joint
		float bev = clamp((pe.x - gw) / max(tile_bevel, 1e-3), 0.0, 1.0);
		float dh = (1.0 - grout) * (bev < 1.0 ? (1.0 - bev) * 2.0 : 0.0) * tile_bump;
		vec2 g2 = eg * dh;
		if (grout_multiply) {
			// quilted fabric: every stitched square puffs up like a pillow (smooth sine cushion)
			vec2 qf = fract(uv2 / pattern_size);
			vec2 sn = sin(qf * 3.14159);
			vec2 cs = cos(qf * 3.14159) * 3.14159 / pattern_size;
			g2 = vec2(cs.x * sn.y, sn.x * cs.y) * tile_bump * pattern_size * 0.35;
			col *= 0.84 + 0.16 * sqrt(max(sn.x * sn.y, 0.0));
		}
		grad += ta * g2.x + ba * g2.y;
		rough = mix(rough, 0.9, grout);
		clear *= 1.0 - grout;
		// slight per-tile tilt (hand-laid tiles catch the light differently)
		vec2 tilt = (th_hash22(pe.yz + 9.1) - 0.5) * 0.03 * (1.0 - grout);
		grad += ta * tilt.x + ba * tilt.y;
	}
#ifndef LOW
	// shared noise fields (reused by the layers below: compiled shader size = driver memory)
	float q1 = th_vnoise(p * 1.3 + 2.0);
	float q2 = th_vnoise(p * 6.0 + 7.0);
	float q3 = th_vnoise(p * 23.0);
	// ---------- stone & flecks ----------
	if (stone > 0) {
		vec3 sp = p * stone_scale;
		float sfw = fw * stone_scale;
		float t1 = th_vnoise(sp * 0.55);
		float t2 = th_vnoise(sp * 1.8 + 3.0);
		if (stone == 1) {
			// marble: two families of warped veins over soft clouding
			float warp = t1 * 1.6 + t2 * 0.7;
			float v = abs(sin((sp.x * 0.8 + sp.y * 0.5 + sp.z * 0.35) * 1.7 + warp * 3.2));
			float vein = 1.0 - smoothstep(0.0, 0.05 + 0.12 * t2, v);
			float v2 = abs(sin((sp.z * 1.1 - sp.x * 0.7 + sp.y * 0.3) * 3.1 + warp * 5.0));
			float fine = (1.0 - smoothstep(0.0, 0.04, v2)) * smoothstep(0.35, 0.7, t1);
			col *= 0.93 + 0.1 * t2;
			col = mix(col, tint2.rgb, clamp(vein * 0.8 + fine * 0.55 * th_band(3.0, sfw), 0.0, 1.0) * stone_amount);
		} else if (stone == 2) {
			// granite: dense light + dark grains (fades to their average far away)
			float vis = th_band(50.0, sfw);
			float light = smoothstep(0.66, 0.72, th_vnoise(sp * 42.0));
			float dark = smoothstep(0.63, 0.7, th_vnoise(sp * 50.0 + 7.7));
			vec3 speck = mix(mix(col * (0.8 + 0.4 * t2), tint2.rgb * (0.85 + 0.3 * t2), light), tint3.rgb, dark * (1.0 - light));
			col = mix(col * 0.6 + tint2.rgb * 0.22 + tint3.rgb * 0.18, speck, vis);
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
				float ch = (1.0 - smoothstep(r - sfw, r + sfw, dist)) * step(0.25, h.y);
				vec3 cc = h.x < 0.3 ? tint2.rgb : (h.x < 0.6 ? tint3.rgb : (h.x < 0.8 ? vec3(0.95, 0.94, 0.9) : vec3(0.35, 0.34, 0.33)));
				cc = mix(cc, vec3(dot(cc, vec3(0.33))), 0.25) * (0.85 + 0.3 * h.y);
				chipc = mix(chipc, cc, ch);
				vis = max(vis, th_band(1.0 / cs, sfw));
			}
			col = mix(col * 0.75 + (tint2.rgb + tint3.rgb) * 0.125, chipc, vis);
		} else {
			// linoleum / cardboard mottle
			col = mix(col, tint2.rgb, smoothstep(0.45, 0.75, t1 * 0.6 + t2 * 0.4) * 0.5 * stone_amount);
			col *= 0.96 + 0.08 * mix(0.5, q3, th_band(23.0, fw));
		}
	}
	// ---------- micro relief ----------
	float rfmax = relief == 1 ? max(relief_freq.x, max(relief_freq.y, relief_freq.z)) : (relief == 7 ? 34.0 : 31.25);
	// far away every relief octave is already faded out (th_band): skip the noise entirely there
	if (relief > 0 && relief_amount > 0.0 && rfmax * fw * relief_scale < 0.42) {
		vec3 rp = p * relief_scale;
		float rfw = fw * relief_scale;
		if (relief == 1) {
			vec3 sv = relief_aniso ? mix(relief_freq, relief_freq.yxz, smoothstep(0.55, 0.8, an.y)) : relief_freq;
			float fmax = max(sv.x, max(sv.y, sv.z));
			vec4 a = th_vnoised(rp * sv);
			vec4 b = th_vnoised(rp * sv * relief_oct + 2.0);
			float b1 = th_band(fmax, rfw);
			float b2 = th_band(fmax * relief_oct, rfw);
			vec3 ga = relief_ridge ? a.yzw * sign(a.x - 0.5) : a.yzw;
			grad += (ga * sv * b1 + b.yzw * sv * (relief_oct * relief_amp2) * b2) * relief_amp * relief_scale;
			float tone = relief_ridge ? abs(a.x - 0.5) * 2.0 - 0.5 : a.x - 0.5;
			float streak = tone * b1 + (b.x - 0.5) * 0.6 * b2;
			rough += streak * relief_rough;
			col *= (1.0 + streak * relief_tone) * (1.0 + (q1 - 0.5) * relief_tone * 0.4);
		} else if (relief == 7) {
			// wood at macro range: fine grain lines + open pores (short dark dashes along the grain).
			// grain_axis 0: grain along the 2D frame's y (oak veneer, triplanar), 1: along x (laminate rows)
			vec2 pu = (grain_axis == 1 ? uv2.yx : uv2) * relief_scale;
			float pore = th_vnoise2(pu * vec2(75.0, 7.0));
			float dash = smoothstep(0.7, 0.88, pore) * th_band(75.0, rfw);
			vec4 gl = th_vnoised(vec3(pu * vec2(34.0, 1.6), 0.5));
			float bl = th_band(34.0, rfw);
			col *= (1.0 - dash * 0.32) * (1.0 + (gl.x - 0.5) * 0.16 * bl);
			vec2 gg = gl.yz * vec2(34.0, 1.6) * 0.0008 * bl;
			vec2 gw2 = grain_axis == 1 ? gg.yx : gg;
			grad += ta * gw2.x + ba * gw2.y;
			rough += dash * 0.2 + (gl.x - 0.5) * 0.08 * bl;
		} else if (relief == 8) {
			// plain weave: warp and weft threads crossing (period ~0.9 mm at relief_scale 1)
			vec2 tu = uv2 * relief_scale / 0.032;
			vec2 f = fract(tu);
			float over = mod(floor(tu.x) + floor(tu.y), 2.0);
			float sw = over > 0.5 ? f.x : f.y;
			float dh = cos(sw * 3.14159) * 3.14159 / 0.032 * 0.004;
			vec2 g2 = over > 0.5 ? vec2(dh, 0.0) : vec2(0.0, dh);
			float bd = th_band(relief_scale / 0.032, fw);
			grad += (ta * g2.x + ba * g2.y) * bd * relief_scale;
			col *= 1.0 - (1.0 - sin(sw * 3.14159)) * 0.22 * bd;
		}
		grad *= relief_amount;
	}
	// ---------- wear & dirt ----------
	vec3 wpos = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (wear_amount > 0.0) {
		float wm = clamp(vedge * 1.4, 0.0, 1.0) * wear_amount * (0.4 + 0.6 * smoothstep(0.3, 0.7, q1));
		float worn = smoothstep(0.45, 0.9, q2 * 0.6 + q3 * 0.4 + wm * 0.6) * wm;
		col = mix(col, min(col * 1.25 + vec3(0.05), vec3(1.0)), worn * 0.7);
		rough = mix(rough, max(rough, 0.75), worn);
		clear *= 1.0 - worn;
	}
	float dn = q1 * 0.6 + q2 * 0.4;
	if (dust_amount > 0.0) {
		vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
		float dust = smoothstep(0.5, 0.95, wn.y) * smoothstep(0.35, 0.85, dn) * dust_amount;
		col = mix(col, vec3(0.55, 0.53, 0.5) + col * 0.2, dust * 0.3);
		rough = mix(rough, 0.9, dust * 0.8);
		clear *= 1.0 - dust;
	}
	if (grime_amount > 0.0) {
		float g = (1.0 - smoothstep(0.0, 1.6, wpos.y)) * grime_amount * (0.5 + 0.5 * q2);
		col *= 1.0 - g * 0.3;
		rough = mix(rough, 0.85, g * 0.5);
	}
	bool in_room = room_rect.z > room_rect.x;
	float rdx = min(wpos.x - room_rect.x, room_rect.z - wpos.x);
	float rdz = min(wpos.z - room_rect.y, room_rect.w - wpos.z);
	float floor_up = step(0.7, n.y);
	if (in_room) {
		// dust collects along the skirting and in the corners (and never gets vacuumed there)
		float wall = 1.0 - smoothstep(0.8, 3.6, min(rdx, rdz));
		float corner = (1.0 - smoothstep(0.0, 11.0, rdx)) * (1.0 - smoothstep(0.0, 11.0, rdz));
		float d = clamp(wall * (0.35 + 0.65 * dn) + corner * smoothstep(0.2, 0.65, dn), 0.0, 1.0) * floor_up;
		d *= 0.75 + 0.25 * mix(0.5, q3, th_band(23.0, fw));
		col = mix(col, vec3(0.56, 0.54, 0.5) + col * 0.2, d * 0.55);
		rough = mix(rough, 0.95, d * 0.8);
		clear *= 1.0 - d;
	}
	if (scuff_amount > 0.0) {
		// floor: rubber-sole / chair scuff marks (short dark arcs), fine scratches in the varnish,
		// worn varnish in the busy middle of the room
		vec2 sp = wpos.xz;
		vec2 cell = floor(sp / 9.0);
		vec2 h = th_hash22(cell);
		vec2 c = (cell + 0.25 + 0.5 * h) * 9.0;
		float ang = th_hash21(cell + 5.0) * 6.2832;
		vec2 dir = vec2(cos(ang), sin(ang));
		vec2 d = sp - c;
		float r = 2.0 + 2.5 * h.x;
		float arc = abs(length(d + vec2(-dir.y, dir.x) * r) - r);
		float mark = (1.0 - smoothstep(0.02, 0.06 + fw, arc)) * (1.0 - smoothstep(0.6, 1.8, abs(dot(d, dir)))) * step(0.55, h.y);
		float traffic = smoothstep(0.4, 0.8, th_vnoise(vec3(sp * 0.04, 1.0))) * (in_room ? smoothstep(6.0, 20.0, min(rdx, rdz)) : 1.0);
		vec3 fp = vec3(sp.x, 0.0, sp.y);
		float fine = fw < 0.04 ? (th_scratch(fp, vec3(0.0, 1.0, 0.0), fw, 1.3) + th_scratch(fp + 0.37, vec3(0.0, 1.0, 0.0), fw, 0.8)) * (1.0 - smoothstep(0.025, 0.04, fw)) : 0.0;
		float sa = scuff_amount * floor_up;
		float s = clamp(mark * 0.8 + fine * 0.6, 0.0, 1.0) * sa;
		col = mix(col, col * 0.7, mark * sa * 0.6) * (1.0 + fine * sa * 0.12);
		rough = mix(mix(rough, min(rough + 0.35, 1.0), s), min(rough + 0.12, 1.0), traffic * sa);
		clear *= 1.0 - s;
	}
#else
	// LOW: no SSAO on the Mobile renderer. Cheap stand-ins from what the fragment already knows: the sides of
	// furniture and props darken towards the floor they stand on (rooms' floors are at world y 0), and faces
	// that look down (table and shelf undersides, the bed base) sit in their own shade.
	{
		float wy = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
		float wny = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
		float gnd = (1.0 - smoothstep(0.0, 6.0, wy)) * (1.0 - smoothstep(0.3, 0.7, wny));
		float under = 1.0 - smoothstep(-0.9, -0.25, wny);
		col *= (1.0 - 0.3 * gnd) * (1.0 - 0.32 * under);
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
	float spec = specular_value;
#ifdef MOBILE
	// Mobile renderer (Godot 4.7.2): a probe's reflection is blurred to the room's average colour and comes
	// out strong against its ambient, so a glossy floor seen from toy height (always grazing) turned into a
	// grey mirror that hid its colour. Damp the non-metal reflection towards grazing angles; sun glints stay.
	float gz = mix(mix(MOBILE_GRAZE, 1.0, smoothstep(0.0, 0.55, dot(NORMAL, VIEW))), 1.0, metal);
	clear *= gz;
	spec *= mix(0.3, 1.0, gz);
#endif
	ALBEDO = col;
	ROUGHNESS = clamp(rough, 0.03, 1.0);
	METALLIC = metal;
	SPECULAR = spec;
	CLEARCOAT = clear;
	CLEARCOAT_ROUGHNESS = clearcoat_rough;
	RIM = sheen;
	RIM_TINT = sheen_tint;
}

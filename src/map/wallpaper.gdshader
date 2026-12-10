shader_type spatial;
// Kid's-room wallpaper above a painted wainscot, world-space so any wall box gets a continuous pattern.
// Close up it is printed paper: fibre texture, ink that sits slightly proud and is a little glossier,
// strip seams that lift a hair (and don't line up perfectly), brush strokes and knocks on the painted
// wainscot, scuffs where toys hit the wall, a grime line above the skirting.
// pattern (other rooms of the house): 0 stripes + stars (default), 1 plain painted plaster,
// 2 polka dots, 3 gingham check, 4 square tiles up to the rail (kitchen / bathroom splash-back).
// LOW (quality 0) skips the fibre / brush / scuff noise.

#include "res://src/core/shaders/tex_common.gdshaderinc"

uniform vec4 color_a : source_color = vec4(0.62, 0.80, 0.93, 1.0);
uniform vec4 color_b : source_color = vec4(0.70, 0.86, 0.96, 1.0);
uniform vec4 star_color : source_color = vec4(1.0, 0.95, 0.75, 1.0);
uniform vec4 wainscot_color : source_color = vec4(0.97, 0.95, 0.90, 1.0);
uniform float stripe_width = 6.0;
uniform float rail_height = 30.0;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale = 0.03;
uniform int pattern = 0;
uniform bool wainscot = true;
uniform float scuff_amount : hint_range(0.0, 1.0) = 1.0;
uniform float grime_amount : hint_range(0.0, 1.0) = 1.0;
// LOW: analytic ambient occlusion of the room box (no SSAO on the Mobile renderer): the wall darkens towards
// the floor, the ceiling and the room's vertical corners. World xmin, zmin, xmax, zmax (0 = off) + room height.
uniform vec4 ao_rect = vec4(0.0);
uniform float ao_height = 92.0;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	// wall boxes carry no tangents: build a planar frame so the plaster normal map shows
	TANGENT = normalize(vec3(0.0, 0.0, -1.0) * abs(NORMAL.x) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.y) + vec3(1.0, 0.0, 0.0) * abs(NORMAL.z));
	BINORMAL = normalize(vec3(0.0, 1.0, 0.0) * abs(NORMAL.x) + vec3(0.0, 0.0, -1.0) * abs(NORMAL.y) + vec3(0.0, 1.0, 0.0) * abs(NORMAL.z));
}

float star(vec2 p) {
	// 5-point-ish star via polar modulation
	float a = atan(p.y, p.x);
	float r = length(p);
	float k = 0.55 + 0.45 * cos(a * 5.0);
	return smoothstep(0.42 * k + 0.08, 0.40 * k + 0.06, r);
}

void fragment() {
	float u = abs(wnrm.x) > 0.5 ? wpos.z : wpos.x;
	float v = wpos.y;
	float fw = max(length(fwidth(wpos)), 1e-5);
	// paper strips (26 units wide): every strip is hung a hair off (the print doesn't quite line up)
	float strip = floor(u / 26.0);
	vec2 off = (vec2(th_hash21(vec2(strip, 1.0)), th_hash21(vec2(strip, 2.0))) - 0.5) * vec2(0.12, 0.35);
	float pu = u + off.x;
	float pv = v + off.y;
	vec3 col;
	float ink = 0.0; // printed ink coverage (glossier, slightly raised)
	float paint = 0.0; // 1 = painted wood (wainscot) / plaster, 0 = paper
	float in_wains = wainscot ? 1.0 - step(rail_height, v) : 0.0;
	vec2 g2 = vec2(0.0); // height gradient on the wall plane (u, v)
	if (in_wains > 0.5 || pattern == 1) {
		col = in_wains > 0.5 ? wainscot_color.rgb : color_a.rgb;
		paint = 1.0;
		if (in_wains > 0.5) {
			// painted panels with soft vertical grooves
			float g = abs(fract(u / 9.0) - 0.5);
			float groove = smoothstep(0.47, 0.5, g);
			col *= 1.0 - 0.12 * groove;
		}
	} else if (pattern == 4) {
		// square glazed tiles with grout
		vec4 gr = th_grid(vec2(u, v), vec2(3.6), 0.0);
		float grout = 1.0 - smoothstep(0.05 - fw, 0.05 + fw, gr.x);
		float hc = th_hash21(gr.zw);
		col = mix(color_a.rgb * (0.96 + 0.08 * hc), color_b.rgb, grout);
		ink = (1.0 - grout) * 0.8;
	} else {
		if (pattern == 2) {
			// polka dots on a plain ground
			vec2 c = vec2(pu, pv) / 6.0;
			vec2 id = floor(c);
			vec2 f = fract(c + vec2(mod(id.y, 2.0) * 0.5, 0.0)) - 0.5;
			float dot_ = 1.0 - smoothstep(0.22 - fw / 6.0, 0.22 + fw / 6.0, length(f));
			col = mix(color_a.rgb, color_b.rgb, dot_);
			ink = dot_;
		} else if (pattern == 3) {
			// gingham: two overlapping translucent bands
			vec2 c = abs(fract(vec2(pu, pv) / 4.0) - 0.5);
			float bu = step(0.25, c.x);
			float bv = step(0.25, c.y);
			col = mix(vec3(0.98, 0.97, 0.94), color_a.rgb, (bu + bv) * 0.5);
			ink = (bu + bv) * 0.5;
		} else {
			float sp = fract(pu / (stripe_width * 2.0));
			float s = step(0.5, sp);
			col = mix(color_a.rgb, color_b.rgb, s);
			// thin printed pinstripe at each stripe edge
			float edge = min(abs(sp - 0.5), min(sp, 1.0 - sp)) * stripe_width * 2.0;
			col *= 1.0 - 0.06 * smoothstep(0.35, 0.0, edge);
			vec2 cell = vec2(pu, pv) / 9.0;
			vec2 id = floor(cell);
			vec2 f = fract(cell) - 0.5;
			f += 0.18 * vec2(sin(id.x * 12.9 + id.y * 4.1), cos(id.x * 7.3 + id.y * 9.7));
			float pick = step(0.35, fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453));
			float st = star(f * 3.2) * pick;
			float sh = star((f + vec2(-0.012, 0.018)) * 3.2) * pick; // offset copy = printed drop shadow
			col = mix(col, col * 0.86, sh * (1.0 - st));
			col = mix(col, star_color.rgb, st * 0.88);
			ink = st;
		}
		// seam between strips: a faint line, the paper edge lifts a hair
		float seam = abs(fract(u / 26.0) - 0.5) * 26.0;
		float sm = smoothstep(12.95, 13.0, seam);
		col *= 1.0 - 0.05 * sm;
		g2.x += (smoothstep(12.85, 12.97, seam) - sm) * 0.06 * sign(fract(u / 26.0) - 0.5);
	}
#ifndef LOW
	if (paint < 0.5) {
		// paper fibres + ink texture (only at macro range)
		vec4 fa = th_vnoised(vec3(u * 38.0, v * 14.0, 0.5));
		float bf = th_band(38.0, fw);
		g2 += fa.yz * vec2(38.0, 14.0) * 0.00035 * bf;
		col *= 0.985 + 0.03 * mix(0.5, fa.x, bf);
		float speck = th_vnoise(vec3(u * 70.0, v * 70.0, 3.0));
		col *= 1.0 - ink * 0.05 * mix(0.5, speck, th_band(70.0, fw)); // uneven ink lay-down
	} else {
		// brush strokes in the paint (vertical on the wainscot), roller stipple on plaster
		vec4 b = in_wains > 0.5 ? th_vnoised(vec3(u * 9.0, v * 0.6, 1.5)) : th_vnoised(vec3(u * 4.0, v * 4.0, 1.5));
		vec2 bs = in_wains > 0.5 ? vec2(9.0, 0.6) : vec2(4.0, 4.0);
		g2 += b.yz * bs * (in_wains > 0.5 ? 0.0035 : 0.004) * th_band(9.0, fw);
		col *= 0.985 + 0.03 * b.x;
	}
	// knocks and scuffs at toy height: grey rubber marks, a few dents in the paint
	float low = 1.0 - smoothstep(4.0, 16.0, v);
	vec2 sc = vec2(u, v) / vec2(7.0, 3.0);
	vec2 sid = floor(sc);
	vec2 sh2 = th_hash22(sid);
	vec2 sf = (fract(sc) - 0.3 - 0.4 * sh2) * vec2(7.0, 3.0);
	float mark = (1.0 - smoothstep(0.0, 0.08 + fw, abs(sf.y + sf.x * (sh2.x - 0.5) * 0.4))) * (1.0 - smoothstep(0.3, 1.2 + sh2.y, abs(sf.x)));
	mark *= step(0.6, th_hash21(sid + 4.0)) * low * scuff_amount;
	col = mix(col, col * 0.62, mark * 0.7);
	// grime line just above the skirting, darker in the dust band
	float grime = (1.0 - smoothstep(4.6, 7.5, v)) * grime_amount * (0.6 + 0.4 * th_vnoise(vec3(u * 0.7, v * 2.0, 9.0)));
	col *= 1.0 - grime * 0.12;
#endif
	// chair rail line
	if (wainscot) {
		float rail = smoothstep(1.2, 0.8, abs(v - rail_height));
		col = mix(col, vec3(1.0, 0.98, 0.94), rail);
	}
#ifdef LOW
	if (ao_rect.z > ao_rect.x) {
		float adx = min(wpos.x - ao_rect.x, ao_rect.z - wpos.x);
		float adz = min(wpos.z - ao_rect.y, ao_rect.w - wpos.z);
		bool xf = abs(wnrm.x) > 0.5;
		// the corner term only on the room's own wall planes (not on the jambs of doorways and windows)
		float corner = (1.0 - smoothstep(0.0, 14.0, xf ? adz : adx)) * (1.0 - step(1.0, xf ? adx : adz));
		float lowf = 1.0 - smoothstep(0.0, 16.0, v);
		float topf = 1.0 - smoothstep(0.0, 12.0, ao_height - v);
		col *= (1.0 - 0.36 * lowf) * (1.0 - 0.26 * topf) * (1.0 - 0.3 * corner * corner);
	}
#endif
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.85, 0.62, ink), 0.55, paint * in_wains);
	SPECULAR = 0.3;
	vec2 nuv = vec2(u, v) * normal_scale;
	vec3 nm = texture(plaster_normal, nuv).rgb;
	nm.xy += g2 * 0.5;
	NORMAL_MAP = nm;
	NORMAL_MAP_DEPTH = 0.6;
}

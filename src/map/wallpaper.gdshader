shader_type spatial;
// Kid's-room wallpaper: soft vertical stripes with tiny stars, a painted wainscot below the rail.
// World-space so any wall box gets continuous pattern.
// The other rooms of the house reuse it (same shader variant): plain paint (stripe/star amounts 0)
// and glazed square tiles with grout below and/or above the rail (bathroom). Defaults = bedroom.

uniform vec4 color_a : source_color = vec4(0.62, 0.80, 0.93, 1.0);
uniform vec4 color_b : source_color = vec4(0.70, 0.86, 0.96, 1.0);
uniform vec4 star_color : source_color = vec4(1.0, 0.95, 0.75, 1.0);
uniform vec4 wainscot_color : source_color = vec4(0.97, 0.95, 0.90, 1.0);
uniform float stripe_width = 6.0;
uniform float rail_height = 30.0;
uniform sampler2D plaster_normal : hint_normal, filter_linear_mipmap, repeat_enable;
uniform float normal_scale = 0.03;
uniform float star_amount = 1.0;        // 0 = no printed stars
uniform float stripe_amount = 1.0;      // 0 = flat colour_a (paint)
uniform int lower_style = 0;            // below the rail: 0 painted wainscot, 1 glazed tiles
uniform int upper_style = 0;            // above the rail: 0 paper / paint, 1 glazed tiles
uniform vec4 tile_color : source_color = vec4(0.66, 0.87, 0.88, 1.0);
uniform vec4 tile_color_b : source_color = vec4(0.74, 0.91, 0.91, 1.0);
uniform vec4 grout_color : source_color = vec4(0.93, 0.93, 0.91, 1.0);
uniform float tile_size = 4.4;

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

// Glazed square tiles: colour (slight per-tile shade), grout mask and a bevel slope for the normal.
vec3 tiles(vec2 p, out float grout, out vec2 slope) {
	vec2 c = p / tile_size;
	vec2 id = floor(c);
	vec2 f = fract(c);
	vec2 e = min(f, 1.0 - f);
	grout = 1.0 - smoothstep(0.035, 0.06, min(e.x, e.y));
	float b = 0.14;
	slope = vec2(f.x < b ? -(1.0 - f.x / b) : (f.x > 1.0 - b ? 1.0 - (1.0 - f.x) / b : 0.0),
		f.y < b ? -(1.0 - f.y / b) : (f.y > 1.0 - b ? 1.0 - (1.0 - f.y) / b : 0.0)) * (1.0 - grout);
	float h = fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 col = mix(tile_color.rgb, tile_color_b.rgb, step(0.72, h)) * (0.97 + 0.05 * fract(h * 7.31));
	return mix(col, grout_color.rgb, grout);
}

void fragment() {
	float u = abs(wnrm.x) > 0.5 ? wpos.z : wpos.x;
	float v = wpos.y;
	vec3 col;
	float tiled = 0.0;
	float grout = 0.0;
	vec2 slope = vec2(0.0);
	if ((v < rail_height && lower_style == 1) || (v >= rail_height && upper_style == 1)) {
		col = tiles(vec2(u, v), grout, slope);
		tiled = 1.0;
	} else if (v < rail_height) {
		// wainscot: painted panels with soft vertical grooves
		float g = abs(fract(u / 9.0) - 0.5);
		float groove = smoothstep(0.47, 0.5, g);
		col = wainscot_color.rgb * (1.0 - 0.12 * groove);
	} else {
		float sp = fract(u / (stripe_width * 2.0));
		float s = step(0.5, sp) * stripe_amount;
		col = mix(color_a.rgb, color_b.rgb, s);
		// thin printed pinstripe at each stripe edge
		float edge = min(abs(sp - 0.5), min(sp, 1.0 - sp)) * stripe_width * 2.0;
		col *= 1.0 - 0.06 * stripe_amount * smoothstep(0.35, 0.0, edge);
		vec2 cell = vec2(u, v) / 9.0;
		vec2 id = floor(cell);
		vec2 f = fract(cell) - 0.5;
		f += 0.18 * vec2(sin(id.x * 12.9 + id.y * 4.1), cos(id.x * 7.3 + id.y * 9.7));
		float pick = step(0.35, fract(sin(dot(id, vec2(12.9898, 78.233))) * 43758.5453)) * star_amount;
		float st = star(f * 3.2) * pick;
		float sh = star((f + vec2(-0.012, 0.018)) * 3.2) * pick; // offset copy = printed drop shadow
		col = mix(col, col * 0.86, sh * (1.0 - st));
		col = mix(col, star_color.rgb, st * 0.88);
		// paper strips: faint vertical seams every 26 units
		float seam = abs(fract(u / 26.0) - 0.5) * 26.0;
		col *= 1.0 - 0.05 * stripe_amount * smoothstep(12.95, 13.0, seam);
	}
	// paper fibre grain (cheap value noise)
	vec2 gp = vec2(u, v) * 2.3;
	float gn = fract(sin(dot(floor(gp), vec2(27.17, 91.31))) * 15731.743);
	col *= 0.985 + 0.03 * gn * (1.0 - tiled);
	// chair rail line
	float rail = smoothstep(1.2, 0.8, abs(v - rail_height));
	col = mix(col, vec3(1.0, 0.98, 0.94), rail);
	ALBEDO = col;
	ROUGHNESS = mix(0.85, mix(0.18, 0.9, grout), tiled);
	SPECULAR = mix(0.3, 0.55, tiled);
	vec2 nuv = vec2(u, v) * normal_scale;
	vec3 plaster = texture(plaster_normal, nuv).rgb;
	vec3 tile_n = normalize(vec3(slope * 0.45, 1.0)) * 0.5 + 0.5;
	NORMAL_MAP = mix(plaster, tile_n, tiled);
	NORMAL_MAP_DEPTH = 0.6;
}

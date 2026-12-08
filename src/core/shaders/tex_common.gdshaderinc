// Shared procedural texturing helpers (toy_plastic, surface, wallpaper). Included, so no extra
// shader variant. All detail is procedural and band-limited by the pixel footprint (`fw`, scene
// units per pixel), so it stays sharp at 2-5 cm from a surface and fades out instead of aliasing
// far away. Units: 1 unit ~ 2.8 cm.
// Shaders compiled for the Low profile (#define LOW, Mats.low_variant) only get the cheap 2D helpers:
// unused code still costs compile time and driver memory.

float th_hash21(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

vec2 th_hash22(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.xx + p3.yz) * p3.zy);
}

// 2D value noise in [0, 1].
float th_vnoise2(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(th_hash21(i), th_hash21(i + vec2(1, 0)), f.x), mix(th_hash21(i + vec2(0, 1)), th_hash21(i + vec2(1, 1)), f.x), f.y);
}

// How much of a feature of `freq` cycles per unit survives at footprint `fw` (units per pixel):
// 1 when it spans several pixels, 0 once it would alias.
float th_band(float freq, float fw) {
	return 1.0 - smoothstep(0.16, 0.42, freq * fw);
}

// Smooth cell pattern in 2D: (distance to the nearest grid line, normalized 0..0.5), cell id.
// size = cell size in units, stagger = row offset (0.5 = running bond).
vec4 th_grid(vec2 p, vec2 size, float stagger) {
	vec2 q = p / size;
	float row = floor(q.y);
	q.x += stagger * row;
	vec2 id = floor(q);
	vec2 f = fract(q) - 0.5;
	vec2 d = (0.5 - abs(f)) * size; // distance to the cell border, in units
	return vec4(min(d.x, d.y), d.x < d.y ? 0.0 : 1.0, id);
}

// Hexagonal cells, w = distance between parallel edges in units. Returns (distance to the edge in units, 0, id).
vec4 th_hex(vec2 p, float w) {
	vec2 s = vec2(1.0, 1.7320508);
	vec2 q = p / w;
	vec4 hc = floor(vec4(q, q - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 h = vec4(q - hc.xy * s, q - (hc.zw + 0.5) * s);
	vec4 g = dot(h.xy, h.xy) < dot(h.zw, h.zw) ? vec4(h.xy, hc.xy) : vec4(h.zw, hc.zw + 0.5);
	vec2 a = abs(g.xy);
	float e = 0.5 - max(dot(a, s * 0.5), a.x);
	return vec4(e * w, 0.0, g.zw);
}

#ifndef LOW
float th_hash31(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

vec3 th_hash33(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// 3D value noise in [0, 1].
float th_vnoise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(th_hash31(i), th_hash31(i + vec3(1, 0, 0)), f.x),
				   mix(th_hash31(i + vec3(0, 1, 0)), th_hash31(i + vec3(1, 1, 0)), f.x), f.y),
			   mix(mix(th_hash31(i + vec3(0, 0, 1)), th_hash31(i + vec3(1, 0, 1)), f.x),
				   mix(th_hash31(i + vec3(0, 1, 1)), th_hash31(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// 3D value noise with its analytic gradient: (value in [0, 1], d/dx, d/dy, d/dz) - Inigo Quilez.
vec4 th_vnoised(vec3 x) {
	vec3 i = floor(x);
	vec3 w = fract(x);
	vec3 u = w * w * (3.0 - 2.0 * w);
	vec3 du = 6.0 * w * (1.0 - w);
	float a = th_hash31(i);
	float b = th_hash31(i + vec3(1, 0, 0));
	float c = th_hash31(i + vec3(0, 1, 0));
	float d = th_hash31(i + vec3(1, 1, 0));
	float e = th_hash31(i + vec3(0, 0, 1));
	float f = th_hash31(i + vec3(1, 0, 1));
	float g = th_hash31(i + vec3(0, 1, 1));
	float h = th_hash31(i + vec3(1, 1, 1));
	float k1 = b - a;
	float k2 = c - a;
	float k3 = e - a;
	float k4 = a - b - c + d;
	float k5 = a - c - e + g;
	float k6 = a - b - e + f;
	float k7 = -a + b + c - d + e - f - g + h;
	return vec4(a + k1 * u.x + k2 * u.y + k3 * u.z + k4 * u.x * u.y + k5 * u.y * u.z + k6 * u.z * u.x + k7 * u.x * u.y * u.z,
		du * vec3(k1 + k4 * u.y + k6 * u.z + k7 * u.y * u.z,
				  k2 + k5 * u.z + k4 * u.x + k7 * u.z * u.x,
				  k3 + k6 * u.x + k5 * u.y + k7 * u.x * u.y));
}

// Perturbs the view-space normal N with an object-space height gradient (units: height / unit).
vec3 th_perturb(vec3 N, vec3 grad_obj, mat3 normal_to_view) {
	vec3 g = normal_to_view * grad_obj;
	return normalize(N - (g - dot(g, N) * N));
}

// One fine scratch per cell (cs = cell size), drawn in the surface plane (object normal n) so it reads
// as a line on any face. Returns its coverage (fades to a faint average once thinner than a pixel).
float th_scratch(vec3 p, vec3 n, float fw, float cs) {
	vec3 cell = floor(p / cs);
	vec3 h = th_hash33(cell);
	vec3 c = (cell + 0.3 + 0.4 * h) * cs;
	vec3 dir = th_hash33(cell + 7.31) - 0.5;
	dir -= dot(dir, n) * n;
	float dl = length(dir);
	dir /= max(dl, 1e-4);
	vec3 d = p - c;
	d -= dot(d, n) * n;
	float t = dot(d, dir);
	float dist = length(d - t * dir);
	float len = cs * (0.12 + 0.18 * h.z);
	float w = 0.0035 + fw * 0.8;
	float line = (1.0 - smoothstep(0.0, w, dist)) * (1.0 - smoothstep(len * 0.45, len, abs(t)));
	return line * min(1.0, 0.0055 / w) * step(0.3, h.y) * step(1e-3, dl);
}

// A child's fingerprint in some cells (finger pad ~ 0.6 x 0.45 units): (oily mask, ridge 0..1).
// Ridges (~0.6 mm) only show at macro range; further away the print turns into a soft smudge.
vec2 th_print(vec3 p, vec3 n, float fw) {
	float cs = 1.8;
	vec3 cell = floor(p / cs);
	vec3 h = th_hash33(cell + 41.0);
	if (h.x > 0.42) {
		return vec2(0.0);
	}
	vec3 c = (cell + 0.36 + 0.28 * th_hash33(cell + 13.0)) * cs;
	vec3 d = p - c;
	d -= dot(d, n) * n;
	vec3 ax = th_hash33(cell + 5.0) - 0.5;
	ax -= dot(ax, n) * n;
	ax /= max(length(ax), 1e-4);
	float a = dot(d, ax);
	float b = length(d - a * ax);
	float e = length(vec2(a / 0.3, b / 0.22));
	float mask = 1.0 - smoothstep(0.5, 1.0, e);
	float rr = length(vec2(a * 1.12 + 0.03, b)) + 0.012 * sin(a * 21.0 + b * 13.0);
	float freq = 45.0;
	float ridge = 0.5 + 0.5 * sin(rr * freq * 6.2831853);
	ridge = mix(0.5, ridge, th_band(freq, fw));
	return vec2(mask * (0.6 + 0.4 * h.y), ridge);
}
#endif

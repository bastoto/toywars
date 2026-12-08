class_name Mats
extends RefCounted
## Material factory. Shared (cached) materials keep draw-call state changes low (Switch budget).

static var _cache := {}


## Perf (shared shader): every distinct StandardMaterial3D feature set compiles its own shader, and
## each one costs ~35-45 MB of driver memory on High (~10-15 MB on Low). plastic(), matte(), metal(),
## soft_plastic(), hit-flash and toy-eye materials therefore share ONE feature set: rim + clearcoat +
## emission + backlight on, with zero amounts where a look doesn't use them (identical result).
## art(), books() and decal() use the same set plus their texture (one variant per texture setup).
static func lit_base(m: StandardMaterial3D) -> StandardMaterial3D:
	m.rim_enabled = true
	m.clearcoat_enabled = true
	m.emission_enabled = true
	m.emission_energy_multiplier = 0.0
	m.backlight_enabled = true # backlight colour stays black unless a look sets it (soft_plastic)
	return m


## Glossy toy plastic. Shared instance per colour unless unique = true.
static func plastic(c: Color, rough := 0.36, unique := false) -> StandardMaterial3D:
	var key := "p_%s_%.2f" % [c.to_html(), rough]
	if not unique and _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.0
	m.metallic_specular = 0.55
	m.rim_enabled = true
	m.rim = 0.22
	m.rim_tint = 0.6
	m.clearcoat_enabled = true
	m.clearcoat = 0.35
	m.clearcoat_roughness = 0.25
	lit_base(m)
	if not unique:
		_cache[key] = m
	return m


## Turns a plastic material into soft, waxy, slightly translucent polyethylene (green army men):
## light shines through thin parts (backlight), broader sheen, rim from behind.
static func soft_plastic(m: StandardMaterial3D, c: Color) -> void:
	m.roughness = 0.52
	m.backlight_enabled = true
	m.backlight = c.lightened(0.25) * 0.55
	m.rim_enabled = true
	m.rim = 0.4
	m.rim_tint = 0.35


## Soft matte material (fabric, paper, painted wood without texture).
static func matte(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "m_%s_%.2f" % [c.to_html(), rough]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic_specular = 0.3
	m.rim = 0.0
	m.clearcoat = 0.0
	lit_base(m)
	_cache[key] = m
	return m


static func metal(c: Color, rough := 0.3) -> StandardMaterial3D:
	var key := "x_%s_%.2f" % [c.to_html(), rough]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = 0.85
	m.rim = 0.0
	m.clearcoat = 0.0
	lit_base(m)
	_cache[key] = m
	return m


static func emissive(c: Color, energy := 2.0) -> StandardMaterial3D:
	var key := "e_%s_%.2f" % [c.to_html(), energy]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energy
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_cache[key] = m
	return m


## Unshaded, alpha-blended (effects). Always unique so it can fade independently.
static func fx(c: Color, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


## --- colour-batched toy surfaces ---------------------------------------------------------------
## toy(c) returns a per-colour material (correct on its own), tagged so MeshMerge can merge every
## colour of the same finish into ONE draw with the colour baked into vertex colours.
## Finishes: gloss (hard toy plastic), satin (painted plastic, wax), paint (painted wood furniture: brush
## strokes, chipped edges), matte (paper, fabric),
## soft (army-man polyethylene: waxy, a bit translucent), metal, rubber, leaf, plush (fur/felt toys).
## Detail & wear keys (see toy_plastic.gdshader): relief (0 moulded, 1 brushed paint, 2 brushed metal,
## 3 pebbled rubber, 4 plush fibre, 5 waxy) + relief_amount, wear_mode (0 whitened scuffs, 1 paint chips
## showing wear_color, 2 polished) + wear_amount, smudge_amount (fingerprints), scratch_amount,
## dust_amount, grime_amount (floor contact), sheen_amount. Parameters only: still ONE shader variant.
const PAINT_UNDER := Color(0.86, 0.79, 0.67) # pale primer / bare wood under chipped paint
const FINISHES := {
	"gloss": {"clearcoat_amount": 0.35, "clearcoat_rough": 0.25, "rim_amount": 0.22, "specular_amount": 0.55, "micro_strength": 0.8, "edge_highlight": 0.22,
		"relief": 0, "relief_amount": 1.0, "wear_mode": 0, "wear_amount": 0.4, "smudge_amount": 0.75, "scratch_amount": 0.55, "dust_amount": 0.3, "grime_amount": 0.55},
	"satin": {"clearcoat_amount": 0.12, "clearcoat_rough": 0.45, "rim_amount": 0.14, "specular_amount": 0.45, "micro_strength": 1.3, "edge_highlight": 0.3,
		"relief": 0, "relief_amount": 0.7, "wear_mode": 0, "wear_amount": 0.3, "smudge_amount": 0.5, "scratch_amount": 0.3, "dust_amount": 0.3, "grime_amount": 0.6},
	"paint": {"clearcoat_amount": 0.12, "clearcoat_rough": 0.45, "rim_amount": 0.14, "specular_amount": 0.45, "micro_strength": 1.3, "edge_highlight": 0.3,
		"relief": 1, "relief_amount": 1.0, "wear_mode": 1, "wear_amount": 0.42, "wear_color": PAINT_UNDER, "smudge_amount": 0.4, "scratch_amount": 0.3, "dust_amount": 0.4, "grime_amount": 0.7},
	"matte": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.6, "rim_amount": 0.1, "specular_amount": 0.3, "micro_strength": 1.6, "edge_highlight": 0.18,
		"relief": 0, "relief_amount": 0.6, "wear_mode": 0, "wear_amount": 0.3, "smudge_amount": 0.35, "dust_amount": 0.35, "grime_amount": 0.6},
	"soft": {"clearcoat_amount": 0.05, "clearcoat_rough": 0.5, "rim_amount": 0.35, "specular_amount": 0.5, "micro_strength": 1.2, "edge_highlight": 0.25, "backlight_amount": 0.22,
		"relief": 5, "relief_amount": 1.0, "wear_mode": 0, "wear_amount": 0.3, "smudge_amount": 0.4, "scratch_amount": 0.3, "dust_amount": 0.2, "grime_amount": 0.5, "sheen_amount": 0.3},
	"metal": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.3, "rim_amount": 0.05, "specular_amount": 0.5, "micro_strength": 1.0, "edge_highlight": 0.35, "metallic_amount": 0.9,
		"relief": 2, "relief_amount": 1.0, "wear_mode": 2, "wear_amount": 0.6, "smudge_amount": 0.6, "scratch_amount": 0.7, "dust_amount": 0.2, "grime_amount": 0.4},
	"leaf": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.6, "rim_amount": 0.45, "specular_amount": 0.3, "micro_strength": 1.6, "edge_highlight": 0.1, "backlight_amount": 0.65,
		"relief": 0, "relief_amount": 0.8},
	"rubber": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.7, "rim_amount": 0.12, "specular_amount": 0.35, "micro_strength": 2.0, "edge_highlight": 0.1,
		"relief": 3, "relief_amount": 1.0, "wear_mode": 0, "wear_amount": 0.35, "scratch_amount": 0.25, "dust_amount": 0.5, "grime_amount": 0.85},
	"plush": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.8, "rim_amount": 0.6, "rim_tint_amount": 0.35, "specular_amount": 0.2, "micro_strength": 1.0, "edge_highlight": 0.0, "backlight_amount": 0.25,
		"relief": 4, "relief_amount": 1.0, "dust_amount": 0.15, "grime_amount": 0.45, "sheen_amount": 0.7},
}
static var _toy_shader: Shader = null


static func toy_shader() -> Shader:
	if _toy_shader == null:
		var src: Shader = load("res://src/core/shaders/toy_plastic.gdshader")
		_toy_shader = low_variant(src) if Settings.quality == 0 else src
	return _toy_shader


## Low profile (quality 0): the same shader source compiled with LOW defined, which strips the
## procedural detail behind `#ifndef LOW` (also inside the shared include).
static func low_variant(src: Shader) -> Shader:
	var sh := Shader.new()
	sh.code = src.code.replace("shader_type spatial;", "shader_type spatial;" + char(10) + "#define LOW")
	return sh


static func _toy_mat(c: Color, rough: float, finish: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = toy_shader()
	m.set_shader_parameter("albedo", c)
	m.set_shader_parameter("roughness", rough)
	var f: Dictionary = FINISHES.get(finish, FINISHES.gloss)
	for k in f:
		m.set_shader_parameter(k, f[k])
	return m


static func toy(c: Color, rough := 0.36, finish := "gloss") -> ShaderMaterial:
	var bkey := "%s_%.2f" % [finish, rough]
	var key := "y_%s_%s" % [c.to_html(), bkey]
	if _cache.has(key):
		return _cache[key]
	var m := _toy_mat(c, rough, finish)
	m.set_meta("vc_key", bkey)
	m.set_meta("vc_color", c)
	_cache[key] = m
	return m


## The white material merged colour-batched meshes use (colour lives in the vertices).
static func batch_base(m: Material) -> Material:
	var bkey: String = m.get_meta("vc_key")
	var key := "yb_" + bkey
	if _cache.has(key):
		return _cache[key]
	var b := (m as ShaderMaterial).duplicate() as ShaderMaterial
	b.set_shader_parameter("albedo", Color.WHITE)
	b.remove_meta("vc_key")
	b.remove_meta("vc_color")
	_cache[key] = b
	return b


## Fabric with an optional print. mapping 0 = print fitted over the XZ footprint `plane` (rugs),
## 1 = print tiled triplanar at print_scale (duvet, pillow). weave = texture folder for the weave normal.
## Drawn by surface.gdshader (kind 1): weave normal map + procedural thread weave at macro range,
## sheen, fold darkening, dust; same shader variant as every other surface.
static func fabric(tint: Color, print_path := "", mapping := 1, print_scale := 0.04, plane := Vector2(64, 44), weave := "fabric_pattern_05", weave_scale := 0.12, sheen := 0.35) -> ShaderMaterial:
	var key := "f_%s_%s_%d_%.3f_%s_%s_%.3f_%.2f" % [tint.to_html(), print_path, mapping, print_scale, plane, weave, weave_scale, sheen]
	if _cache.has(key):
		return _cache[key]
	var prm := {"kind": 1, "tint": tint, "roughness_value": 0.9, "specular_value": 0.25, "sheen": sheen, "sheen_tint": 0.85,
		"crease_darken": 0.15, "relief": 8, "relief_amount": 1.0, "dust_amount": 0.25, "grime_amount": 0.5,
		"normal": weave, "map_scale": weave_scale, "normal_strength": 1.0, "use_rough": false}
	if print_path != "" and ResourceLoader.exists(print_path):
		prm["use_albedo"] = true
		prm["albedo_tex"] = load(print_path)
		if mapping == 0:
			prm["fit_plane"] = plane
		else:
			prm["albedo_scale"] = print_scale
	var m := surface_material(prm)
	_cache[key] = m
	return m


## Printed art from the generated atlas (posters, drawings, labels) - mesh UVs pick the region.
## surface.gdshader kind 2: paper fibre relief at macro range, gloss coat for glossy prints.
static func art(rough := 0.6, gloss := false) -> Material:
	var key := "a_%.2f_%s" % [rough, gloss]
	if _cache.has(key):
		return _cache[key]
	var m := surface_material({"kind": 2, "albedo": ArtRegions.ATLAS, "roughness_value": rough, "specular_value": 0.4,
		"clearcoat_value": 0.5 if gloss else 0.0, "clearcoat_rough": 0.15, "relief": 6, "relief_amount": 0.4 if gloss else 1.0,
		"dust_amount": 0.2})
	_cache[key] = m
	return m


## Every book (covers, spines, page edges, open pages) shares this one atlas material, so a book is a
## single draw call and its art shows both at rest and on the flapping rig. Board corners rub white.
static func books() -> Material:
	if _cache.has("books"):
		return _cache["books"]
	var m := surface_material({"kind": 2, "albedo": ArtRegions.BOOKS, "roughness_value": 0.62, "specular_value": 0.4,
		"sheen": 0.12, "sheen_tint": 0.6, "relief": 6, "relief_amount": 1.0, "wear_amount": 0.7, "dust_amount": 0.3})
	_cache["books"] = m
	return m


## Printed decals cut out of the art atlas (alpha scissor: stays in the opaque pass, no sorting).
static func decal() -> StandardMaterial3D:
	if _cache.has("decal"):
		return _cache["decal"]
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(ArtRegions.ATLAS):
		m.albedo_texture = load(ArtRegions.ATLAS)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.roughness = 0.4
	m.metallic_specular = 0.5
	m.clearcoat_enabled = true
	m.clearcoat = 0.3
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.rim = 0.0
	lit_base(m) # charred copies of wrecked toys' decals then stay on this variant too (perf)
	_cache["decal"] = m
	return m


## Clear window glass: faint tint, sharp reflections.
static func glass(tint := Color(0.85, 0.93, 1.0, 0.12)) -> StandardMaterial3D:
	var key := "g_%s" % tint.to_html()
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.04
	m.metallic_specular = 0.9
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cache[key] = m
	return m


## Textured material with triplanar mapping (floors, walls, furniture). world = false maps in the
## object's own space so the texture sticks to things that move (physics props).
static func textured(albedo_path: String, normal_path := "", rough_path := "", scale := 0.05, tint := Color.WHITE, rough := 0.8, world := false) -> StandardMaterial3D:
	var key := "t_%s_%s_%.3f_%s_%s" % [albedo_path, normal_path, scale, tint.to_html(), world]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	m.roughness = rough
	if albedo_path != "" and ResourceLoader.exists(albedo_path):
		m.albedo_texture = load(albedo_path)
	if normal_path != "" and ResourceLoader.exists(normal_path):
		m.normal_enabled = true
		m.normal_texture = load(normal_path)
	if rough_path != "" and ResourceLoader.exists(rough_path):
		m.roughness_texture = load(rough_path)
		m.roughness = 1.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = world
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


## --- unified surface shader + material library ------------------------------------------------
## surface.gdshader draws floors, wood, fabrics, prints and every library surface: ONE shader variant
## (~40 MB of driver memory on High per variant, see docs/PERFORMANCE.md). Presets = parameters only.
## Quick use:  Mats.surface("tile_checker")   Mats.surface("plaster", Color("#c8e0c0"))
##             Mats.surface("laminate", Color.WHITE, {"room": room_size})   (dust along the walls)
## opts override any shader parameter, plus: "world" (world-space mapping for big static surfaces),
## "room" (Vector3 room size centred on the origin: wall/corner dust on floors), "scale" (texture
## repeats per unit for albedo + maps), "maps" / "albedo" / "normal" (texture folder or path).
## Units: 1 unit ~ 2.8 cm. See docs/ART.md "Material library" for intent and costs.
const TEXD := "res://assets/textures/"
const SURFACES := {
	# --- floors ---
	"laminate": {"maps": "laminate_floor_02", "scale": 0.022, "planar": true, "plank_rows": 8.0, "plank_row_phase": 0.52, "normal_strength": 1.2,
		"roughness_value": 0.95, "clearcoat_value": 0.3, "clearcoat_rough": 0.3, "relief": 7, "relief_amount": 1.0, "scuff_amount": 0.8, "grime_amount": 0.0},
	"hardwood": {"maps": "oak_veneer_01", "scale": 0.045, "planar": true, "pattern": 5, "pattern_size": Vector2(4.2, 38.0), "grout_width": 0.08,
		"tint3": Color(0.2, 0.13, 0.08), "tile_bevel": 0.12, "tile_jitter": 0.12, "tint": Color(0.82, 0.66, 0.5), "roughness_value": 0.9, "clearcoat_value": 0.35,
		"clearcoat_rough": 0.25, "relief": 7, "scuff_amount": 0.8},
	"parquet": {"maps": "herringbone_parquet", "scale": 0.016, "planar": true, "roughness_value": 0.9, "clearcoat_value": 0.35, "clearcoat_rough": 0.3,
		"relief": 7, "scuff_amount": 0.7},
	"tile_floor": {"pattern": 1, "pattern_size": Vector2(10.7, 10.7), "grout_width": 0.14, "tint": Color(0.93, 0.9, 0.84), "tint3": Color(0.55, 0.53, 0.5),
		"tile_jitter": 0.04, "tile_bevel": 0.3, "roughness_value": 0.35, "clearcoat_value": 0.4, "relief": 1, "relief_amount": 0.5, "scuff_amount": 0.4, "planar": true},
	"tile_checker": {"pattern": 3, "pattern_size": Vector2(7.1, 7.1), "grout_width": 0.1, "tint": Color(0.95, 0.94, 0.9), "tint2": Color(0.12, 0.12, 0.14),
		"tint3": Color(0.6, 0.6, 0.58), "tile_jitter": 0.03, "tile_bevel": 0.25, "roughness_value": 0.3, "clearcoat_value": 0.5, "relief": 1, "relief_amount": 0.5,
		"scuff_amount": 0.5, "planar": true},
	"tile_hex": {"pattern": 2, "pattern_size": Vector2(1.8, 1.8), "grout_width": 0.09, "tint": Color(0.96, 0.96, 0.94), "tint3": Color(0.62, 0.63, 0.64),
		"tile_jitter": 0.05, "tile_bevel": 0.12, "roughness_value": 0.3, "clearcoat_value": 0.4, "relief": 1, "relief_amount": 0.4, "planar": true},
	"terrazzo": {"stone": 3, "stone_scale": 1.0, "tint": Color(0.88, 0.86, 0.82), "tint2": Color(0.8, 0.5, 0.42), "tint3": Color(0.45, 0.55, 0.62),
		"roughness_value": 0.35, "clearcoat_value": 0.5, "relief": 1, "relief_amount": 0.3, "scuff_amount": 0.5, "planar": true},
	"linoleum": {"stone": 4, "stone_scale": 0.6, "tint": Color(0.78, 0.84, 0.72), "tint2": Color(0.65, 0.72, 0.6), "roughness_value": 0.5,
		"clearcoat_value": 0.25, "relief": 1, "relief_amount": 0.4, "scuff_amount": 0.7, "planar": true},
	"carpet": {"tint": Color(0.42, 0.52, 0.75), "roughness_value": 1.0, "specular_value": 0.2, "sheen": 0.45, "sheen_tint": 0.7, "relief": 4,
		"relief_amount": 1.0, "dust_amount": 0.2},
	# --- walls ---
	"tile_wall": {"pattern": 4, "pattern_size": Vector2(5.4, 2.7), "grout_width": 0.1, "tint": Color(0.95, 0.96, 0.95), "tint3": Color(0.75, 0.75, 0.73),
		"tile_jitter": 0.025, "tile_bevel": 0.35, "roughness_value": 0.18, "clearcoat_value": 0.7, "clearcoat_rough": 0.08, "relief": 1, "relief_amount": 0.8},
	"tile_mint": {"pattern": 1, "pattern_size": Vector2(3.6, 3.6), "grout_width": 0.1, "tint": Color(0.62, 0.85, 0.78), "tint3": Color(0.9, 0.9, 0.88),
		"tile_jitter": 0.05, "tile_bevel": 0.25, "roughness_value": 0.2, "clearcoat_value": 0.7, "clearcoat_rough": 0.08, "relief": 1, "relief_amount": 0.8},
	"plaster": {"normal": "painted_plaster_wall", "scale": 0.04, "normal_strength": 0.6, "tint": Color(0.93, 0.91, 0.86), "roughness_value": 0.85,
		"specular_value": 0.35, "relief": 5, "relief_amount": 1.0},
	"brick": {"maps": "brick_4", "scale": 0.028, "tex_saturation": 0.85, "tex_contrast": 1.05, "roughness_value": 1.0, "normal_strength": 1.3,
		"specular_value": 0.3, "dust_amount": 0.3},
	# --- counters, fixtures ---
	"marble": {"stone": 1, "stone_scale": 0.7, "tint": Color(0.95, 0.94, 0.92), "tint2": Color(0.55, 0.57, 0.62), "roughness_value": 0.12,
		"clearcoat_value": 0.6, "clearcoat_rough": 0.05, "relief": 1, "relief_amount": 0.2, "wear_amount": 0.3},
	"granite": {"stone": 2, "stone_scale": 1.0, "tint": Color(0.22, 0.22, 0.24), "tint2": Color(0.75, 0.73, 0.7), "tint3": Color(0.06, 0.06, 0.07),
		"roughness_value": 0.15, "clearcoat_value": 0.6, "clearcoat_rough": 0.05, "relief": 1, "relief_amount": 0.2},
	"steel": {"tint": Color(0.78, 0.79, 0.8), "metallic_value": 1.0, "roughness_value": 0.4, "relief": 2, "relief_amount": 1.0, "wear_amount": 0.4},
	"chrome": {"tint": Color(0.92, 0.93, 0.95), "metallic_value": 1.0, "roughness_value": 0.06, "relief": 1, "relief_amount": 0.15},
	"enamel": {"tint": Color(0.97, 0.97, 0.96), "roughness_value": 0.12, "clearcoat_value": 1.0, "clearcoat_rough": 0.05, "specular_value": 0.6,
		"relief": 1, "relief_amount": 0.6, "wear_amount": 0.3},
	"ceramic": {"tint": Color(0.98, 0.95, 0.88), "roughness_value": 0.15, "clearcoat_value": 0.9, "clearcoat_rough": 0.06, "relief": 1,
		"relief_amount": 1.0, "wear_amount": 0.4},
	"rubber": {"tint": Color(0.18, 0.18, 0.2), "roughness_value": 0.85, "specular_value": 0.35, "relief": 3, "relief_amount": 0.6, "relief_scale": 3.0,
		"dust_amount": 0.4},
	# --- upholstery, textiles ---
	"leather": {"maps": "leather_white", "scale": 0.06, "tex_saturation": 0.0, "tex_contrast": 1.2, "tint": Color(0.55, 0.3, 0.18),
		"roughness_value": 0.75, "clearcoat_value": 0.2, "clearcoat_rough": 0.35, "sheen": 0.15, "wear_amount": 0.5, "relief": 3, "relief_amount": 0.3},
	"velvet": {"maps": "velour_velvet", "scale": 0.1, "tex_saturation": 0.0, "tex_contrast": 1.3, "tint": Color(0.35, 0.45, 0.75), "kind": 1,
		"roughness_value": 1.0, "specular_value": 0.25, "sheen": 0.65, "sheen_tint": 0.4, "crease_darken": 0.2, "dust_amount": 0.2},
	"fabric": {"normal": "fabric_pattern_05", "scale": 0.16, "kind": 1, "tint": Color(0.8, 0.75, 0.62), "roughness_value": 0.92, "specular_value": 0.25,
		"sheen": 0.35, "sheen_tint": 0.85, "crease_darken": 0.15, "relief": 8, "dust_amount": 0.25},
	"gingham": {"maps": "fabric_pattern_07", "scale": 0.12, "kind": 1, "roughness_value": 0.95, "specular_value": 0.25, "sheen": 0.35,
		"sheen_tint": 0.85, "crease_darken": 0.15, "relief": 8},
	# --- wood, paper ---
	"oak": {"maps": "oak_veneer_01", "scale": 0.03, "roughness_value": 0.85, "clearcoat_value": 0.35, "clearcoat_rough": 0.25, "relief": 7,
		"relief_amount": 1.0, "wear_amount": 0.55, "dust_amount": 0.3, "grime_amount": 0.5},
	"cardboard": {"tint": Color(0.68, 0.52, 0.35), "tint2": Color(0.58, 0.43, 0.28), "stone": 4, "stone_scale": 1.5, "roughness_value": 0.95,
		"specular_value": 0.3, "relief": 6, "relief_amount": 2.0, "relief_scale": 0.7,
		"wear_amount": 0.6, "dust_amount": 0.4},
	"paper": {"tint": Color(0.97, 0.96, 0.92), "roughness_value": 0.9, "specular_value": 0.35, "relief": 6, "relief_amount": 1.0},
}
## Kept in _cache (not a static var) so Settings' quit-time `Mats._cache.clear()` releases it too.
static func surface_shader() -> Shader:
	if not _cache.has("__surface_shader"):
		var src: Shader = load("res://src/core/shaders/surface.gdshader")
		_cache["__surface_shader"] = low_variant(src) if Settings.quality == 0 else src
	return _cache["__surface_shader"]


static func surface_names() -> Array:
	return SURFACES.keys()


## A library surface (see SURFACES). tint multiplies the preset colour; opts override parameters.
## "glass" returns Mats.glass() (a transparent StandardMaterial3D: one more shader variant, ~40 MB on High).
static func surface(name: String, tint := Color.WHITE, opts := {}) -> Material:
	if name == "glass":
		return glass()
	var key := "s_%s_%s_%s" % [name, tint.to_html(), str(opts)]
	if _cache.has(key):
		return _cache[key]
	var prm: Dictionary = (SURFACES.get(name, SURFACES.plaster) as Dictionary).duplicate()
	prm["tint"] = (prm.get("tint", Color.WHITE) as Color) * tint
	prm.merge(opts, true)
	var m := surface_material(prm)
	_cache[key] = m
	return m


## Builds a surface.gdshader material from a parameter dictionary (shader uniforms + the helper keys
## maps / albedo / normal / scale / world / room, see surface()). Not cached: use surface() for presets.
static func surface_material(prm: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = surface_shader()
	for k: String in prm:
		var v: Variant = prm[k]
		match k:
			"maps", "albedo", "normal":
				var dir := str(v)
				var is_file := dir.ends_with(".png") or dir.ends_with(".jpg")
				if k != "normal":
					var ap := dir if is_file else TEXD + dir + "/albedo.jpg"
					if ResourceLoader.exists(ap):
						m.set_shader_parameter("use_albedo", true)
						m.set_shader_parameter("albedo_tex", load(ap))
				if k != "albedo" and not is_file:
					var np := TEXD + dir + "/normal.jpg"
					var rp := TEXD + dir + "/rough.jpg"
					if ResourceLoader.exists(np):
						m.set_shader_parameter("use_normal", true)
						m.set_shader_parameter("normal_tex", load(np))
					if ResourceLoader.exists(rp):
						m.set_shader_parameter("use_rough", true)
						m.set_shader_parameter("rough_tex", load(rp))
			"scale":
				m.set_shader_parameter("albedo_scale", v)
				m.set_shader_parameter("map_scale", v)
			"world":
				m.set_shader_parameter("world_space", v)
			"room":
				var rs: Vector3 = v
				m.set_shader_parameter("room_rect", Vector4(-rs.x * 0.5, -rs.z * 0.5, rs.x * 0.5, rs.z * 0.5))
			_:
				m.set_shader_parameter(k, v)
	return m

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
## Finishes: gloss (hard toy plastic), satin (painted wood/plastic), matte (paper, fabric),
## soft (army-man polyethylene: waxy, a bit translucent), metal, rubber.
const FINISHES := {
	"gloss": {"clearcoat_amount": 0.35, "clearcoat_rough": 0.25, "rim_amount": 0.22, "specular_amount": 0.55, "micro_strength": 0.8, "edge_highlight": 0.22},
	"satin": {"clearcoat_amount": 0.12, "clearcoat_rough": 0.45, "rim_amount": 0.14, "specular_amount": 0.45, "micro_strength": 1.3, "edge_highlight": 0.3},
	"matte": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.6, "rim_amount": 0.1, "specular_amount": 0.3, "micro_strength": 1.6, "edge_highlight": 0.18},
	"soft": {"clearcoat_amount": 0.05, "clearcoat_rough": 0.5, "rim_amount": 0.35, "specular_amount": 0.5, "micro_strength": 1.2, "edge_highlight": 0.25, "backlight_amount": 0.22},
	"metal": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.3, "rim_amount": 0.05, "specular_amount": 0.5, "micro_strength": 1.0, "edge_highlight": 0.35, "metallic_amount": 0.9},
	"leaf": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.6, "rim_amount": 0.45, "specular_amount": 0.3, "micro_strength": 1.6, "edge_highlight": 0.1, "backlight_amount": 0.65},
	"rubber": {"clearcoat_amount": 0.0, "clearcoat_rough": 0.7, "rim_amount": 0.12, "specular_amount": 0.35, "micro_strength": 2.0, "edge_highlight": 0.1},
}
static var _toy_shader: Shader = null


static func toy_shader() -> Shader:
	if _toy_shader == null:
		var src: Shader = load("res://src/core/shaders/toy_plastic.gdshader")
		if Settings.quality == 0:
			_toy_shader = Shader.new()
			_toy_shader.code = src.code.replace("#ifndef LOW", "#ifdef TOY_NEVER_DEFINED")
		else:
			_toy_shader = src
	return _toy_shader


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
static func fabric(tint: Color, print_path := "", mapping := 1, print_scale := 0.04, plane := Vector2(64, 44), weave := "fabric_pattern_05", weave_scale := 0.12, sheen := 0.35) -> ShaderMaterial:
	var key := "f_%s_%s_%d_%.3f_%s_%s_%.3f" % [tint.to_html(), print_path, mapping, print_scale, plane, weave, weave_scale]
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://src/core/shaders/fabric.gdshader")
	m.set_shader_parameter("tint", tint)
	if print_path != "" and ResourceLoader.exists(print_path):
		m.set_shader_parameter("use_print", true)
		m.set_shader_parameter("print_tex", load(print_path))
	m.set_shader_parameter("mapping", mapping)
	m.set_shader_parameter("print_scale", print_scale)
	m.set_shader_parameter("plane_size", plane)
	var wn := "res://assets/textures/%s/normal.jpg" % weave
	if ResourceLoader.exists(wn):
		m.set_shader_parameter("weave_normal", load(wn))
	m.set_shader_parameter("weave_scale", weave_scale)
	m.set_shader_parameter("sheen", sheen)
	_cache[key] = m
	return m


## Printed art from the generated atlas (posters, drawings, labels) — mesh UVs pick the region.
static func art(rough := 0.6, gloss := false) -> StandardMaterial3D:
	var key := "a_%.2f_%s" % [rough, gloss]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(ArtRegions.ATLAS):
		m.albedo_texture = load(ArtRegions.ATLAS)
	m.roughness = rough
	m.metallic_specular = 0.4
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.clearcoat_enabled = true # also when not glossy (amount 0): one shader for both looks (perf)
	m.clearcoat = 0.5 if gloss else 0.0
	m.clearcoat_roughness = 0.15
	m.rim = 0.0
	lit_base(m) # same shader variant as books() (perf)
	_cache[key] = m
	return m


## Every book (covers, spines, page edges, open pages) shares this one atlas material, so a book is a
## single draw call and its art shows both at rest and on the flapping rig.
static func books() -> StandardMaterial3D:
	if _cache.has("books"):
		return _cache["books"]
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(ArtRegions.BOOKS):
		m.albedo_texture = load(ArtRegions.BOOKS)
	m.roughness = 0.62
	m.metallic_specular = 0.4
	m.rim_enabled = true
	m.rim = 0.12
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.clearcoat = 0.0
	lit_base(m) # same shader variant as art() (perf)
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

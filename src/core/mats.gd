class_name Mats
extends RefCounted
## Material factory. Shared (cached) materials keep draw-call state changes low (Switch budget).

static var _cache := {}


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
	if not unique:
		_cache[key] = m
	return m


## Soft matte material (fabric, paper, painted wood without texture).
static func matte(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "m_%s_%.2f" % [c.to_html(), rough]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic_specular = 0.3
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


## Textured material with world-space triplanar mapping (floors, walls, furniture).
static func textured(albedo_path: String, normal_path := "", rough_path := "", scale := 0.05, tint := Color.WHITE, rough := 0.8) -> StandardMaterial3D:
	var key := "t_%s_%s_%.3f_%s" % [albedo_path, normal_path, scale, tint.to_html()]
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
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m

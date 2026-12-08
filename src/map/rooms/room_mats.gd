class_name RoomMats
extends RefCounted
## Every surface material of the house rooms, one function per surface, so the material library
## (tex branch) can be swapped in at merge time without touching the room code.
## Nothing here adds a shader variant: it reuses Mats.toy finishes (colour-batched), Mats.textured
## (albedo + normal + roughness maps, object-space triplanar, like the laminate floor), Mats.fabric,
## the wallpaper shader (new uniforms only) and art() = same feature set as Mats.art with the house atlas.
## The bedroom functions return exactly what MapBuilder used before the shell refactor.

const TEX := "res://assets/textures/"
static var _cache := {}


static func _tex(folder: String, scale: float, tint := Color.WHITE) -> Material:
	var p := TEX + folder + "/"
	if not ResourceLoader.exists(p + "albedo.jpg"):
		return Mats.toy(tint, 0.6, "satin")
	return Mats.textured(p + "albedo.jpg", p + "normal.jpg", p + "rough.jpg", scale, tint)


# --- house shell ------------------------------------------------------------------------------

## Floor: bedroom laminate, kitchen checker lino, bathroom octagon-and-dot tiles, living-room parquet.
static func floor(theme: String) -> Material:
	match theme:
		"kitchen": return _tex("house_checker", 1.0 / 72.0)
		"bathroom": return _tex("house_octagon", 1.0 / 44.0)
		"living_room": return _tex("house_parquet", 1.0 / 44.0)
	return Mats.textured(TEX + "laminate_floor_02/albedo.jpg", TEX + "laminate_floor_02/normal.jpg", TEX + "laminate_floor_02/rough.jpg", 0.022)


## Walls (wallpaper shader, world space). room.wallpaper = [colour A, colour B] overrides the paint.
static func walls(theme: String, room: Dictionary) -> ShaderMaterial:
	var wp := ShaderMaterial.new()
	wp.shader = load("res://src/map/wallpaper.gdshader")
	var def: Array = {"kitchen": ["#f7e6b0", "#f7e6b0"], "bathroom": ["#f4f1e6", "#f4f1e6"],
		"living_room": ["#cfdcb8", "#dbe6c7"]}.get(theme, ["#9ecbee", "#b3dbf5"])
	var cols: Array = room.get("wallpaper", def)
	wp.set_shader_parameter("color_a", Color(str(cols[0])))
	wp.set_shader_parameter("color_b", Color(str(cols[1])))
	if ResourceLoader.exists(TEX + "painted_plaster_wall/normal.jpg"):
		wp.set_shader_parameter("plaster_normal", load(TEX + "painted_plaster_wall/normal.jpg"))
	match theme:
		"kitchen": # sunny painted walls, panelled wainscot (mostly behind the cabinets)
			wp.set_shader_parameter("star_amount", 0.0)
			wp.set_shader_parameter("stripe_amount", 0.0)
			wp.set_shader_parameter("wainscot_color", Color("#fbf6ea"))
		"bathroom": # glazed aqua tiles up to the rail, pale paint above
			wp.set_shader_parameter("star_amount", 0.0)
			wp.set_shader_parameter("stripe_amount", 0.0)
			wp.set_shader_parameter("lower_style", 1)
			wp.set_shader_parameter("tile_color", Color("#9fdcdc"))
			wp.set_shader_parameter("tile_color_b", Color("#b6e8e4"))
			wp.set_shader_parameter("grout_color", Color("#eef1ee"))
			wp.set_shader_parameter("tile_size", 4.6)
		"living_room": # wide sage stripes, no stars, cream panelling
			wp.set_shader_parameter("star_amount", 0.0)
			wp.set_shader_parameter("stripe_width", 9.0)
			wp.set_shader_parameter("wainscot_color", Color("#f6f1e4"))
	return wp


static func ceiling() -> Material:
	return Mats.matte(Color(0.97, 0.97, 0.95))


## Skirting, chair rail, crown moulding, door casing, switches.
static func trim() -> Material:
	return Mats.toy(Color(0.98, 0.97, 0.94), 0.45, "satin")


static func window_frame() -> Material:
	return Mats.toy(Color(0.98, 0.98, 0.96), 0.42, "satin")


static func door() -> Material:
	return Mats.toy(Color(0.96, 0.95, 0.92), 0.45, "satin")


static func brass() -> Material:
	return Mats.toy(Color(0.9, 0.75, 0.45), 0.3, "metal")


static func curtain(theme: String) -> Material:
	match theme:
		"kitchen": return gingham()
		"bathroom": return Mats.fabric(Color(0.62, 0.86, 0.88), "", 1, 0.04, Vector2.ONE, "denim_fabric", 0.1, 0.5)
		"living_room": return Mats.fabric(Color(0.86, 0.6, 0.3), "", 1, 0.04, Vector2.ONE, "denim_fabric", 0.1, 0.55)
	return Mats.fabric(Color(1.0, 0.72, 0.5), "", 1, 0.04, Vector2.ONE, "denim_fabric", 0.1, 0.5)


static func curtain_tie(theme: String) -> Material:
	match theme:
		"kitchen": return Mats.toy(Color(0.93, 0.3, 0.28), 0.55, "matte")
		"bathroom": return Mats.toy(Color(1.0, 1.0, 0.98), 0.55, "matte")
		"living_room": return Mats.toy(Color(0.45, 0.6, 0.45), 0.55, "matte")
	return Mats.toy(Color(1.0, 0.85, 0.3), 0.55, "matte")


# --- kitchen ----------------------------------------------------------------------------------

## Red gingham print (curtains, tea towel, table runner, chair pads).
static func gingham() -> Material:
	return Mats.fabric(Color(1, 1, 1), TEX + "art/house_gingham.png", 1, 0.09, Vector2.ONE, "denim_fabric", 0.1, 0.45)


## White subway tiles between the countertop and the wall cabinets.
static func backsplash() -> Material:
	return _tex("house_subway", 1.0 / 21.6)


static func cabinet() -> Material:
	return Mats.toy(Color(0.62, 0.82, 0.76), 0.5, "satin")


static func cabinet_dark() -> Material:
	return Mats.toy(Color(0.47, 0.67, 0.62), 0.55, "satin")


## Butcher-block worktop / table top (object-space oak: sticks to moving tables too).
static func worktop() -> Material:
	return PropCatalog.wood(Color(1.0, 0.92, 0.8), false)


static func table_wood() -> Material:
	return PropCatalog.wood(Color(0.95, 0.8, 0.62), false)


static func steel() -> Material:
	return Mats.toy(Color(0.78, 0.8, 0.82), 0.28, "metal")


static func chrome() -> Material:
	return Mats.toy(Color(0.9, 0.92, 0.95), 0.12, "metal")


static func black_glass() -> Material:
	return Mats.toy(Color(0.1, 0.1, 0.12), 0.08, "gloss")


static func fridge_enamel() -> Material:
	return Mats.toy(Color(0.98, 0.86, 0.8), 0.22, "gloss")


static func soap_foam() -> Material:
	return Mats.toy(Color(0.86, 0.9, 0.94), 0.7, "soft")


# --- bathroom ---------------------------------------------------------------------------------

## Porcelain / enamel (tub, toilet, basin).
static func porcelain() -> Material:
	return Mats.toy(Color(0.97, 0.97, 0.96), 0.16, "gloss")


static func bath_water() -> Material:
	return Mats.toy(Color(0.45, 0.8, 0.9), 0.04, "gloss")


## Cartoon mirror: pale glossy blue (catches the probe a little) + white streaks (see the vanity).
static func mirror() -> Material:
	return Mats.toy(Color(0.74, 0.86, 0.92), 0.06, "gloss")


static func mirror_streak() -> Material:
	return Mats.toy(Color(0.97, 0.99, 1.0), 0.06, "gloss")


static func vanity_wood() -> Material:
	return Mats.toy(Color(0.98, 0.97, 0.95), 0.45, "satin")


static func towel(c: Color) -> Material:
	return Mats.fabric(c, "", 1, 0.04, Vector2.ONE, "knitted_fleece", 0.35, 0.55)


static func bath_mat(c: Color) -> Material:
	return Mats.fabric(c, "", 1, 0.04, Vector2.ONE, "knitted_fleece", 0.22, 0.6)


static func wicker() -> Material:
	return Mats.toy(Color(0.86, 0.72, 0.5), 0.75, "matte")


# --- living room ------------------------------------------------------------------------------

static func sofa_fabric() -> Material:
	return Mats.fabric(Color(0.38, 0.55, 0.72), "", 1, 0.04, Vector2.ONE, "fabric_pattern_05", 0.18, 0.5)


static func armchair_fabric() -> Material:
	return Mats.fabric(Color(0.92, 0.62, 0.35), "", 1, 0.04, Vector2.ONE, "fabric_pattern_05", 0.18, 0.5)


static func throw_blanket() -> Material:
	return Mats.fabric(Color(1, 1, 1), TEX + "art/house_plaid.png", 1, 0.06, Vector2.ONE, "knitted_fleece", 0.25, 0.45)


static func cushion(c: Color) -> Material:
	return Mats.fabric(c, "", 1, 0.04, Vector2.ONE, "fabric_pattern_05", 0.2, 0.45)


static func dark_wood() -> Material:
	return PropCatalog.wood(Color(0.62, 0.42, 0.3), false)


static func piano_black() -> Material:
	return Mats.toy(Color(0.08, 0.07, 0.08), 0.12, "gloss")


static func brick() -> Material:
	return Mats.toy(Color(0.74, 0.38, 0.3), 0.85, "matte")


static func soot() -> Material:
	return Mats.toy(Color(0.13, 0.11, 0.1), 0.9, "matte")


static func lamp_shade() -> Material:
	return Mats.fabric(Color(0.98, 0.93, 0.8), "", 1, 0.04, Vector2.ONE, "fabric_pattern_05", 0.2, 0.3)


static func leaf() -> Material:
	return Mats.toy(Color(0.28, 0.6, 0.3), 0.5, "leaf")


## The printed rug, fitted over a rug of footprint `plane`.
static func living_rug(plane := Vector2(120, 84)) -> Material:
	return Mats.fabric(Color(1, 1, 1), TEX + "art/house_rug.png", 0, 0.04, plane, "knitted_fleece", 0.22, 0.3)


# --- printed things -----------------------------------------------------------------------------

## Labels, game boxes, drawings, TV picture: the house atlas (HouseArt) with Mats.art's feature set.
static func art(rough := 0.55, gloss := false) -> StandardMaterial3D:
	var key := "a_%.2f_%s" % [rough, gloss]
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	if ResourceLoader.exists(HouseArt.ATLAS):
		m.albedo_texture = load(HouseArt.ATLAS)
	m.roughness = rough
	m.metallic_specular = 0.4
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.clearcoat_enabled = true
	m.clearcoat = 0.5 if gloss else 0.0
	m.clearcoat_roughness = 0.15
	m.rim = 0.0
	Mats.lit_base(m)
	_cache[key] = m
	return m


## The TV picture: same variant as art(), with a soft emission so the screen glows.
static func screen() -> StandardMaterial3D:
	if _cache.has("screen"):
		return _cache["screen"]
	var m := art(0.2, true).duplicate() as StandardMaterial3D
	m.emission = Color(0.75, 0.85, 1.0)
	m.emission_energy_multiplier = 0.35
	_cache["screen"] = m
	return m


static func release() -> void:
	_cache.clear()

class_name RoomMats
extends RefCounted
## Every surface material of the house rooms, one function per surface: the place to retune a room.
## Built on the material library (docs/ART.md "Material library"): Mats.surface presets (one shader
## variant for every surface), Mats.toy finishes (colour-batched), Mats.fabric, Mats.wallpaper_shader().
## The bedroom functions return exactly what the bedroom shell uses on main.
## Palettes follow play feedback ("the bathroom is too bright and white"): mid-to-dark, moderately
## saturated backgrounds so the bright toys pop; white only for small accents (trims, toilet, basins).

const TEX := "res://assets/textures/"
static var _cache := {}


# --- house shell ------------------------------------------------------------------------------

## Floor (size = room size: wall/corner dust). Bedroom laminate; kitchen deep-red/sand checker;
## bathroom slate-blue hex mosaic with dark grout; living-room herringbone parquet.
static func floor(theme: String, size: Vector3) -> Material:
	match theme:
		"kitchen":
			return Mats.surface("tile_checker", Color.WHITE, {"room": size, "tint": Color("#c4ad86"), "tint2": Color("#8e3a33"),
				"tint3": Color("#5b4a40"), "pattern_size": Vector2(9.0, 9.0)})
		"bathroom":
			return Mats.surface("tile_hex", Color.WHITE, {"room": size, "tint": Color("#55728a"), "tint3": Color("#26333d"),
				"pattern_size": Vector2(3.0, 3.0), "clearcoat_value": 0.25, "roughness_value": 0.4})
		"living_room":
			return Mats.surface("parquet", Color.WHITE, {"room": size})
	return Mats.surface("laminate", Color.WHITE, {"room": size})


## Walls: the wallpaper shader (bedroom stripes + stars; other rooms plain paint above a painted
## wainscot). room.wallpaper = [colour A, colour B] overrides the paint.
static func walls(theme: String, room: Dictionary) -> ShaderMaterial:
	var wp := ShaderMaterial.new()
	wp.shader = Mats.wallpaper_shader()
	var def: Array = {"kitchen": ["#cdad6e", "#cdad6e"], "bathroom": ["#bc9d90", "#bc9d90"],
		"living_room": ["#9db38a", "#9db38a"]}.get(theme, ["#9ecbee", "#b3dbf5"])
	var cols: Array = room.get("wallpaper", def)
	wp.set_shader_parameter("color_a", Color(str(cols[0])))
	wp.set_shader_parameter("color_b", Color(str(cols[1])))
	if ResourceLoader.exists(TEX + "painted_plaster_wall/normal.jpg"):
		wp.set_shader_parameter("plaster_normal", load(TEX + "painted_plaster_wall/normal.jpg"))
	match theme:
		"kitchen": # warm mustard paint, teal panelling (mostly behind the cabinets)
			wp.set_shader_parameter("pattern", 1)
			wp.set_shader_parameter("wainscot_color", Color("#4f8a84"))
		"bathroom": # dusty terracotta above the rail; below it the teal tile panels (bathroom decor)
			wp.set_shader_parameter("pattern", 1)
			wp.set_shader_parameter("wainscot_color", Color("#2f6b72"))
		"living_room": # sage paint, warm cream panelling
			wp.set_shader_parameter("pattern", 1)
			wp.set_shader_parameter("wainscot_color", Color("#d9cbb0"))
		"bedroom": # the panelling was near-white (0.97 0.95 0.90) and glared in the sun: warm cream, toys pop more
			wp.set_shader_parameter("wainscot_color", Color("#e6dcc8"))
	return wp


## Low profile: the wallpaper shader's analytic room occlusion (floor, ceiling and corner darkening; the
## Mobile renderer has no SSAO) needs the room box in world space. `shell` is the room's "Room" node: its
## parent carries the room's place in the apartment (offset / quarter turn), identity on single-room maps.
static func wall_ao(wp: ShaderMaterial, size: Vector3, shell: Node3D) -> void:
	if Settings.quality != 0 or Lighting.off("ao"):
		return
	var xf := Transform3D.IDENTITY
	var n: Node = shell
	while n is Node3D:   # (rooms are built outside the tree: no global_transform yet)
		xf = (n as Node3D).transform * xf
		n = n.get_parent()
	var a := xf * Vector3(-size.x * 0.5, 0, -size.z * 0.5)
	var b := xf * Vector3(size.x * 0.5, 0, size.z * 0.5)
	wp.set_shader_parameter("ao_rect", Vector4(minf(a.x, b.x), minf(a.z, b.z), maxf(a.x, b.x), maxf(a.z, b.z)))
	wp.set_shader_parameter("ao_height", size.y)


## Glazed tiles up to the chair rail (bathroom wainscot panels), world-mapped so the grid runs on.
static func wall_tiles(theme: String) -> Material:
	return Mats.surface("tile_mint", Color.WHITE, {"tint": Color("#3b8a8e"), "tint3": Color("#8aa3a0"), "pattern_size": Vector2(4.4, 4.4),
		"world": true, "clearcoat_value": 0.35, "roughness_value": 0.3})


static func ceiling() -> Material:
	return Mats.matte(Color(0.97, 0.97, 0.95))


## Skirting, chair rail, crown moulding, door casing, switches (white accents in every room).
static func trim() -> Material:
	return Mats.toy(Color(0.98, 0.97, 0.94), 0.45, "paint")


static func window_frame() -> Material:
	return Mats.toy(Color(0.98, 0.98, 0.96), 0.42, "paint")


## The door leaf: same door in every room, painted per room (no big white plane in the darker rooms).
static func door(theme := "bedroom") -> Material:
	match theme:
		"kitchen": return Mats.toy(Color("#3f7a75"), 0.45, "paint")
		"bathroom": return Mats.toy(Color("#4b6f74"), 0.45, "paint")
		"living_room": return Mats.toy(Color("#7a5a3e"), 0.45, "paint")
	return Mats.toy(Color(0.96, 0.95, 0.92), 0.45, "paint")


static func brass() -> Material:
	return Mats.toy(Color(0.9, 0.75, 0.45), 0.3, "metal")


static func curtain(theme: String) -> Material:
	match theme:
		"kitchen": return gingham()
		"bathroom": return Mats.surface("fabric", Color.WHITE, {"tint": Color("#d29a42")})
		"living_room": return Mats.surface("fabric", Color.WHITE, {"tint": Color("#d99440")})
	return Mats.fabric(Color(1.0, 0.72, 0.5), "", 1, 0.04, Vector2.ONE, "denim_fabric", 0.1, 0.5)


static func curtain_tie(theme: String) -> Material:
	match theme:
		"kitchen": return Mats.toy(Color(0.93, 0.3, 0.28), 0.55, "matte")
		"bathroom": return Mats.toy(Color("#2e7479"), 0.55, "matte")
		"living_room": return Mats.toy(Color(0.45, 0.6, 0.45), 0.55, "matte")
	return Mats.toy(Color(1.0, 0.85, 0.3), 0.55, "matte")


# --- kitchen ----------------------------------------------------------------------------------

## Red gingham (curtains, tea towel, table runner, chair pads).
static func gingham() -> Material:
	return Mats.surface("gingham")


## Subway tiles between the countertop and the wall cabinets (warm cream glaze, a narrow band).
static func backsplash() -> Material:
	return Mats.surface("tile_wall", Color.WHITE, {"tint": Color("#e6dcc6"), "tint3": Color("#9a9184"), "clearcoat_value": 0.4, "roughness_value": 0.3})


static func cabinet() -> Material:
	return Mats.toy(Color("#3f7f7a"), 0.5, "paint")


static func cabinet_dark() -> Material:
	return Mats.toy(Color("#2f625f"), 0.55, "paint")


## Butcher-block worktop / table top (oak; object space so it sticks to moving things too).
static func worktop() -> Material:
	return PropCatalog.wood(Color(1.0, 0.92, 0.8), false)


static func table_wood() -> Material:
	return PropCatalog.wood(Color(0.95, 0.8, 0.62), false)


static func table_legs() -> Material:
	return Mats.toy(Color("#e6dac2"), 0.45, "paint")


static func chair_paint(i: int) -> Color:
	return [Color("#d49a46"), Color("#3f7f7a")][i % 2]


static func steel() -> Material:
	return Mats.surface("steel")


static func chrome() -> Material:
	return Mats.surface("chrome")


static func black_glass() -> Material:
	return Mats.toy(Color(0.1, 0.1, 0.12), 0.08, "gloss")


## Retro fridge enamel: powder blue (a big plane, kept mid-value).
static func fridge_enamel() -> Material:
	return Mats.surface("enamel", Color.WHITE, {"tint": Color("#86aec4")})


static func soap_foam() -> Material:
	return Mats.toy(Color(0.86, 0.9, 0.94), 0.7, "soft")


# --- bathroom ---------------------------------------------------------------------------------

## White porcelain / enamel (toilet, basins, tub interior and rim): the small white accents.
static func porcelain() -> Material:
	return Mats.surface("enamel")


## The tub's outer panel: painted mustard (a big plane, not white).
static func tub_panel() -> Material:
	return Mats.toy(Color("#cf9437"), 0.35, "paint")


static func bath_water() -> Material:
	return Mats.toy(Color(0.3, 0.66, 0.78), 0.04, "gloss")


## Cartoon mirror: pale glossy blue + white streaks (see the vanity).
static func mirror() -> Material:
	return Mats.toy(Color(0.62, 0.76, 0.84), 0.06, "gloss")


static func mirror_streak() -> Material:
	return Mats.toy(Color(0.9, 0.95, 1.0), 0.06, "gloss")


static func vanity_wood() -> Material:
	return PropCatalog.wood(Color(0.72, 0.5, 0.34), false)


static func vanity_top() -> Material:
	return Mats.surface("marble", Color.WHITE, {"tint": Color("#d8d2c8")})


static func towel(c: Color) -> Material:
	return Mats.fabric(c, "", 1, 0.04, Vector2.ONE, "knitted_fleece", 0.35, 0.55)


static func bath_mat(c: Color) -> Material:
	return Mats.fabric(c, "", 1, 0.04, Vector2.ONE, "knitted_fleece", 0.22, 0.6, Mats.PILE)


static func wicker() -> Material:
	return Mats.toy(Color(0.72, 0.56, 0.36), 0.75, "matte")


## Coloured toilet paper (pastel, not white: a pyramid of white rolls read as a white blob).
static func tp_paper(i: int) -> Material:
	return Mats.toy([Color("#efb0c0"), Color("#9cc4e0"), Color("#eed37a")][i % 3], 0.8, "matte")


# --- living room ------------------------------------------------------------------------------

static func sofa_fabric() -> Material:
	return Mats.surface("fabric", Color.WHITE, {"tint": Color("#4f7fc0"), "sheen": 0.5})


## Woven fabric like the sofa (no extra texture set: Low VRAM budget in the big living room).
static func armchair_fabric() -> Material:
	return Mats.surface("fabric", Color.WHITE, {"tint": Color("#e0843f"), "sheen": 0.5})


static func throw_blanket() -> Material:
	return Mats.fabric(Color(1, 1, 1), TEX + "art/house_plaid.png", 1, 0.06, Vector2.ONE, "knitted_fleece", 0.25, 0.45)


static func cushion(c: Color) -> Material:
	return Mats.surface("fabric", Color.WHITE, {"tint": c, "sheen": 0.45})


static func dark_wood() -> Material:
	return PropCatalog.wood(Color(0.62, 0.42, 0.3), false)


static func piano_black() -> Material:
	return Mats.toy(Color(0.08, 0.07, 0.08), 0.12, "gloss")


## Fireplace surround: the library's running-bond tile pattern tinted as brick and mortar (procedural:
## no photo texture to load, Low VRAM budget in the big living room).
static func brick() -> Material:
	return Mats.surface("tile_wall", Color.WHITE, {"tint": Color("#9c4a36"), "tint3": Color("#c9bba5"), "pattern_size": Vector2(5.6, 2.4),
		"grout_width": 0.12, "tile_jitter": 0.12, "roughness_value": 0.85, "clearcoat_value": 0.0, "relief_amount": 0.3})


static func soot() -> Material:
	return Mats.toy(Color(0.13, 0.11, 0.1), 0.9, "matte")


static func lamp_shade() -> Material:
	return Mats.surface("fabric", Color.WHITE, {"tint": Color("#ead9b4")})


static func leaf() -> Material:
	return Mats.toy(Color(0.28, 0.6, 0.3), 0.5, "leaf")


## The printed rug, fitted over a rug of footprint `plane` (low pile).
static func living_rug(plane := Vector2(120, 84)) -> Material:
	return Mats.fabric(Color(1, 1, 1), TEX + "art/house_rug.png", 0, 0.04, plane, "knitted_fleece", 0.22, 0.3, Mats.PILE)


# --- printed things -----------------------------------------------------------------------------

## Labels, game boxes, drawings, TV picture: the house atlas (HouseArt) printed like Mats.art.
static func art(rough := 0.55, gloss := false) -> Material:
	var key := "a_%.2f_%s" % [rough, gloss]
	var __hit: Variant = _cget(key)
	if __hit != null:
		return __hit
	var m := Mats.surface_material({"kind": 2, "albedo": HouseArt.ATLAS, "roughness_value": rough, "specular_value": 0.4,
		"clearcoat_value": 0.5 if gloss else 0.0, "clearcoat_rough": 0.15, "relief": "paper", "relief_amount": 0.4 if gloss else 1.0,
		"dust_amount": 0.2})
	_cput(key, m)
	return m


## The TV picture (its glow light: Lighting.practicals).
static func screen() -> Material:
	return art(0.2, true)


static func release() -> void:
	_cache.clear()


## Thread-safe cache access (the apartment builds rooms on a worker thread, src/map/house): every read and
## write of _cache goes through these (a recursive Mutex; uncontended it costs ~nothing).
static var _mx := Mutex.new()


static func _cget(k: Variant) -> Variant:
	_mx.lock()
	var v: Variant = _cache.get(k)
	_mx.unlock()
	return v


static func _chas(k: Variant) -> bool:
	_mx.lock()
	var v := _cache.has(k)
	_mx.unlock()
	return v


static func _cput(k: Variant, v: Variant) -> void:
	_mx.lock()
	_cache[k] = v
	_mx.unlock()

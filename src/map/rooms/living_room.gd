class_name LivingRoom
extends RefCounted
## Household objects (interact lane) are loaded on first use only: a room that never builds one (or a
## match with objects off) never compiles their scripts (static memory, docs/INTERACTION.md).
const IX := "res://src/interact/objects/"
## The living room of the house (the biggest room): decor (drum lamp, paintings, photo gallery) and its
## props (sofa with a walkable throw blanket, armchair, coffee table, TV on a stand, brick fireplace with
## embers, bookcase, upright piano + bench, floor lamp, big plant, radiator, rug, cushions, board games,
## building bricks, remote, vase). Invented names only (Space Snakes, Ladder Race, Dino Dash).


# --- decor ------------------------------------------------------------------------------------------

static func decor(room: Dictionary, size: Vector3, shell: Node3D) -> void:
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	if Interact.build_objects(): # living_room.light_switch: a pull cord by the door
		load(IX + "light_switch.gd").make(shell, "light_switch", Vector3(MapBuilder.door_of(room).x - 16.0, 0, hd), PI)
	var h := size.y
	# fabric drum lamp over the coffee table
	for lp in room.get("lamps", []):
		_drum_lamp(shell, Vector3(float(lp[0]), h, float(lp[1])))
	# a seascape over the TV, family photos on the south wall, a kid's drawing by the door
	BathroomRoom._framed(shell, "painting_sea", Vector3(hw - 0.6, 64, -8), Vector3(0, -PI * 0.5, 0), 36.0, Color(0.85, 0.65, 0.3))
	var door_x: float = MapBuilder.door_of(room).x
	var photos := [["photo_0", Vector3(-10, 52, 0), 10.0, Color(0.25, 0.22, 0.2)], ["photo_1", Vector3(4, 57, 0), 9.0, Color(0.85, 0.65, 0.3)],
		["photo_2", Vector3(-6, 66, 0), 8.0, Color(0.95, 0.95, 0.93)], ["photo_0", Vector3(14, 50, 0), 7.0, Color(0.3, 0.55, 0.8)]]
	for p in photos:
		BathroomRoom._framed(shell, p[0], Vector3(float(p[1].x) + 6.0, float(p[1].y), hd - 0.6), Vector3(0, PI, 0), p[2], p[3])
	MapBuilder._taped(shell, "drawing_house", Vector3(door_x - 26.0, 36, hd - 0.25), Vector3(0, PI, 0.06), 10.0)
	if Settings.quality >= 1:
		KitchenRoom._decal(shell, "decal_scuff.png", Vector3(40, 0, 40), Vector3(0, 0.4, 0), Vector3(26, 2, 26))
		KitchenRoom._decal(shell, "decal_scuff.png", Vector3(-80, 0, -50), Vector3(0, 2.2, 0), Vector3(22, 2, 22))
		KitchenRoom._decal(shell, "decal_scribble.png", Vector3(hw, 12, 48), Vector3(0, PI, PI * 0.5), Vector3(14, 2, 14))
		KitchenRoom._decal(shell, "decal_heart.png", Vector3(door_x + 8.0, 46, hd - 1.4), Vector3(-PI * 0.5, 0, 0.2), Vector3(4, 2, 4))


static func _drum_lamp(shell: Node3D, ceiling: Vector3) -> void:
	var brass := RoomMats.brass()
	MeshGen.rcyl(2.2, 0.8, 0.3, brass, ceiling - Vector3(0, 0.4, 0), shell, 16)
	MeshGen.cylinder(0.12, 14.0, Mats.toy(Color(0.15, 0.15, 0.17), 0.5, "matte"), ceiling - Vector3(0, 7.0, 0), shell, -1.0, 6)
	var c := ceiling - Vector3(0, 20.0, 0)
	var shade := RoomMats.lamp_shade()
	var prof := [Vector2(11.0, 0), Vector2(11.0, 6.0)]
	HouseProps.lathe(shell, prof, shade, c, "drum_out", 32)
	HouseProps.lathe(shell, [Vector2(10.8, 6.0), Vector2(10.8, 0)], shade, c, "drum_in", 32)
	var diff := MeshGen.rcyl(10.6, 0.3, 0.1, Mats.emissive(Color(1.0, 0.95, 0.85), 1.1), c + Vector3(0, 0.6, 0), shell, 32)
	diff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for a in 3:
		var ang := TAU * a / 3.0
		var arm := MeshGen.rcyl(0.15, 10.6, 0.05, brass, c + Vector3(cos(ang) * 5.3, 6.0, sin(ang) * 5.3), shell, 6)
		arm.rotation = Vector3(0, -ang, PI * 0.5)


# --- props -------------------------------------------------------------------------------------------

static func build(type: String, b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> bool:
	match type:
		"sofa": _sofa(b, params)
		"armchair": _armchair(b)
		"coffee_table": _coffee_table(b)
		"tv_stand": _tv_stand(b)
		"fireplace": _fireplace(b)
		"bookcase": _bookcase(b, rng)
		"piano": _piano(b)
		"piano_bench": _piano_bench(b)
		"floor_lamp": _floor_lamp(b)
		"big_plant": _big_plant(b)
		"radiator": _radiator(b, params)
		"big_rug": _big_rug(b, params)
		"cushion": _cushion(b, Color(str(params.get("color", "#f2c14e"))))
		"game_box": _game_box(b, int(params.get("kind", rng.randi() % 3)))
		"game_stack": _game_stack(b, params, rng)
		"brick": _brick(b, int(params.get("color", rng.randi() % 6)))
		"brick_tower": _brick_tower(b, params)
		"remote": _remote(b)
		"vase": _vase(b)
		_: return false
	return true


## Sofa (front +Z, length along X): seat 16, rolled arms 23, back ridge 30 (walkable), and a throw
## blanket draped over the -X arm down to the floor: a ramp up onto the back. params.blanket = false: none.
static func _sofa(b: Node3D, params: Dictionary) -> void:
	var L: float = params.get("length", 80.0)
	var D := 32.0
	var fab := RoomMats.sofa_fabric()
	var leg := RoomMats.dark_wood()
	for x in [-L * 0.5 + 4.0, 0.0, L * 0.5 - 4.0]:
		for z in [-D * 0.5 + 3.0, D * 0.5 - 3.0]:
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(0.9, 0), Vector2(1.3, 3.2), Vector2(0, 3.2)], leg, Vector3(x, 0, z), "sofa_leg", 12)
	MeshGen.rbox(Vector3(L, 8.4, D), 2.0, fab, Vector3(0, 7.2, 0), b)
	_upholstered(b, L, D, 16.0, 30.0, 23.0, 7.0, 3, fab, Interact.build_objects())
	PropCatalog.box_col(b, Vector3(L - 14.0, 16.0, D - 7.0), Vector3(0, 8.0, 3.5))
	PropCatalog.box_col(b, Vector3(L, 30.0, 7.0), Vector3(0, 15.0, -D * 0.5 + 3.5))
	for s in [-1.0, 1.0]:
		PropCatalog.box_col(b, Vector3(7.0, 23.0, D), Vector3(s * (L * 0.5 - 3.5), 11.5, 0))
	# throw pillows
	var pc := [Color(0.95, 0.75, 0.3), Color(0.92, 0.45, 0.4)]
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var p := MeshGen.inst(MeshGen.blob(Vector3(11.0, 11.0, 3.6), 3.2, 0.45, 18), RoomMats.cushion(pc[i]), Vector3(s * (L * 0.5 - 13.0), 21.5, -6.0), b)
		p.rotation = Vector3(-0.25, s * 0.3, s * 0.12)
		PropCatalog.box_col(b, Vector3(9.6, 9.6, 3.0), p.position, p.rotation)   # solid like everything a toy can see (docs/PHYSICS.md)
	if bool(params.get("blanket", true)):
		var blanket := RoomMats.throw_blanket()
		var top := Vector3(-L * 0.5 + 8.0, 30.4, -D * 0.5 + 6.0)
		var foot := Vector3(-L * 0.5 - 30.0, 0.3, -D * 0.5 + 6.0)
		HouseProps.drape(b, top, foot, 14.0, 1.4, blanket)
		# the blanket's fold resting on the back
		MeshGen.rbox(Vector3(8.0, 1.6, 14.0), 0.7, blanket, Vector3(-L * 0.5 + 11.0, 30.6, -D * 0.5 + 6.0), b)


## Seat cushions, leaning back cushions, back frame and rolled arms (shared by sofa and armchair).
static func _upholstered(b: Node3D, L: float, D: float, seat: float, back: float, arm: float, aw: float, n: int, fab: Material, lift_first := false) -> void:
	var inner := L - aw * 2.0
	var cw := inner / n
	for i in n:
		var cx := -inner * 0.5 + cw * (i + 0.5)
		if lift_first and i == 0:
			# living_room.sofa_cushion_1: pull it up off the seat (something may be hiding under it)
			var piv := Vector3(cx, seat - 5.0, 3.6 - (D - 8.0) * 0.5)
			var h: Node3D = load(IX + "hinge.gd").make(b, "sofa_cushion_1", "Cushion", piv, Vector3.RIGHT, -1.15, {"pull": "Lift the cushion", "push": "Put the cushion back"})
			h.verb_open = "pull"
			h.verb_close = "push"
			h.snd_open = "curtain_pull"
			h.snd_close = "chest_close"
			h.container = true
			MeshGen.inst(MeshGen.blob(Vector3(cw - 0.6, 5.6, D - 8.0), 3.4, 0.25, 22), fab, Vector3(cx, seat - 2.6, 3.6) - piv, h.leaf)
			h.grab = Vector3(cx, seat - 2.6, 3.6 + (D - 8.0) * 0.5) - piv
			h.target_radius = 4.0
			h.reach = 9.0
			h.item_anchor = Node3D.new()
			h.item_anchor.position = Vector3(cx, seat - 5.2, 4.0)
			b.add_child(h.item_anchor)
			h.finish([[Vector3(cw - 1.0, 3.0, D - 8.0), Vector3(cx, seat - 1.5, 3.6) - piv]])
			continue
		MeshGen.inst(MeshGen.blob(Vector3(cw - 0.6, 5.6, D - 8.0), 3.4, 0.25, 22), fab, Vector3(cx, seat - 2.6, 3.6), b)
		var bc := MeshGen.inst(MeshGen.blob(Vector3(cw - 0.8, 13.0, 6.5), 3.2, 0.3, 22), fab, Vector3(cx, seat + 6.5, -D * 0.5 + 9.6), b)
		bc.rotation.x = -0.2
	MeshGen.rbox(Vector3(L, back - 11.0, 7.0), 3.0, fab, Vector3(0, 11.0 + (back - 11.0) * 0.5, -D * 0.5 + 3.5), b)
	for s in [-1.0, 1.0]:
		var ax: float = s * (L * 0.5 - aw * 0.5)
		MeshGen.rbox(Vector3(aw, arm - 13.0, D), 2.0, fab, Vector3(ax, 11.0 + (arm - 13.0) * 0.5 - 1.0, 0), b)
		var roll := MeshGen.rcyl(aw * 0.62, D, 2.0, fab, Vector3(ax + s * 0.6, arm - aw * 0.55, 0), b, 20)
		roll.rotation.x = PI * 0.5


static func _armchair(b: Node3D) -> void:
	var L := 34.0
	var D := 30.0
	var fab := RoomMats.armchair_fabric()
	var leg := RoomMats.dark_wood()
	for x in [-L * 0.5 + 3.5, L * 0.5 - 3.5]:
		for z in [-D * 0.5 + 3.0, D * 0.5 - 3.0]:
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(0.9, 0), Vector2(1.3, 3.2), Vector2(0, 3.2)], leg, Vector3(x, 0, z), "sofa_leg", 12)
	MeshGen.rbox(Vector3(L, 8.4, D), 2.0, fab, Vector3(0, 7.2, 0), b)
	_upholstered(b, L, D, 16.0, 32.0, 23.0, 6.0, 1, fab)
	PropCatalog.box_col(b, Vector3(L - 12.0, 16.0, D - 7.0), Vector3(0, 8.0, 3.5))
	PropCatalog.box_col(b, Vector3(L, 32.0, 7.0), Vector3(0, 16.0, -D * 0.5 + 3.5))
	for s in [-1.0, 1.0]:
		PropCatalog.box_col(b, Vector3(6.0, 23.0, D), Vector3(s * (L * 0.5 - 3.0), 11.5, 0))
	var p := MeshGen.inst(MeshGen.blob(Vector3(11.0, 11.0, 3.6), 3.2, 0.45, 18), RoomMats.cushion(Color(0.35, 0.62, 0.6)), Vector3(4.0, 21.5, -5.6), b)
	p.rotation = Vector3(-0.25, 0.25, 0.1)
	PropCatalog.box_col(b, Vector3(9.6, 9.6, 3.0), p.position, p.rotation)


## Oak coffee table (top at 16) with a jigsaw in progress and magazines on the lower shelf.
static func _coffee_table(b: Node3D) -> void:
	var W := 44.0
	var D := 28.0
	var H := 16.0
	var wd := RoomMats.table_wood()
	var dark := RoomMats.dark_wood()
	PropCatalog.solid(b, Vector3(W, 2.4, D), Vector3(0, H - 1.2, 0), wd, 0.9)
	PropCatalog.solid(b, Vector3(W - 6.0, 1.2, D - 6.0), Vector3(0, 3.6, 0), wd, 0.5)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var p := Vector3(x * (W * 0.5 - 3.0), 0, z * (D * 0.5 - 3.0))
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.0, 0), Vector2(1.5, H - 3.0), Vector2(1.6, H - 2.4), Vector2(0, H - 2.4)], dark, p, "ctable_leg", 12)
			PropCatalog.box_col(b, Vector3(2.8, H - 2.4, 2.8), p + Vector3(0, (H - 2.4) * 0.5, 0))
	HouseProps.label_quad(b, "puzzle", 18.0, Vector3(-6.0, H + 0.04, 2.0), Vector3(-PI * 0.5, 0, 0.15), 0.6, false)
	var mag := [Color(0.9, 0.35, 0.4), Color(0.3, 0.6, 0.9), Color(0.98, 0.8, 0.3)]
	for i in 3:
		var m := MeshGen.rbox(Vector3(11.0, 0.35, 14.0), 0.1, Mats.toy(mag[i], 0.4, "satin"), Vector3(-8.0 + i * 1.2, 4.4 + i * 0.36, 1.0 + i * 0.8), b)
		m.rotation.y = 0.12 * (i - 1)
	HouseProps.label_quad(b, "puzzle_box", 9.0, Vector3(12.0, 4.6, 2.0), Vector3(-PI * 0.5, 0, -0.2), 0.5, true)


## Low TV cabinet (top 18) with a console, and a flat TV showing a cartoon (glowing screen).
static func _tv_stand(b: Node3D) -> void:
	var W := 56.0
	var D := 14.0
	var H := 18.0
	var white := Mats.toy(Color(0.96, 0.95, 0.92), 0.4, "satin")
	var wd := RoomMats.dark_wood()
	var black := RoomMats.piano_black()
	PropCatalog.solid(b, Vector3(W, H - 3.0, D), Vector3(0, 3.0 + (H - 3.0) * 0.5, 0), white, 0.8)
	PropCatalog.box_col(b, Vector3(W, H, D), Vector3(0, H * 0.5, 0))
	PropCatalog.solid(b, Vector3(W + 1.0, 1.6, D + 1.0), Vector3(0, H - 0.6, 0), wd, 0.6) # top 18.2
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(0.8, 0), Vector2(1.1, 3.0), Vector2(0, 3.0)], wd, Vector3(x * (W * 0.5 - 3.0), 0, z * (D * 0.5 - 2.5)), "tv_leg", 10)
	# open middle shelf with a games console; doors left and right
	MeshGen.rbox(Vector3(16.0, 8.0, 0.4), 0.2, Mats.toy(Color(0.2, 0.2, 0.22), 0.6, "matte"), Vector3(0, 9.5, D * 0.5 - 0.1), b)
	MeshGen.rbox(Vector3(11.0, 2.2, 7.0), 0.5, Mats.toy(Color(0.92, 0.92, 0.94), 0.3, "gloss"), Vector3(0, 7.2, D * 0.5 - 3.0), b)
	var led := MeshGen.rbox(Vector3(3.0, 0.2, 0.2), 0.08, Mats.emissive(Color(0.3, 0.8, 1.0), 3.0), Vector3(0, 7.6, D * 0.5 + 0.55), b)
	led.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(17.0, 11.0, 0.6), 0.5, white, Vector3(s * 17.5, 9.5, D * 0.5 + 0.1), b)
		MeshGen.rbox(Vector3(4.0, 0.7, 0.7), 0.3, RoomMats.brass(), Vector3(s * 10.5, 12.0, D * 0.5 + 0.7), b)
	# the TV on its foot, a soundbar in front
	var tz := -D * 0.5 + 3.0
	PropCatalog.solid(b, Vector3(14.0, 1.0, 6.0), Vector3(0, H + 0.5, tz), black, 0.4)
	MeshGen.rbox(Vector3(3.0, 4.0, 1.0), 0.3, black, Vector3(0, H + 3.0, tz), b)
	PropCatalog.solid(b, Vector3(52.0, 30.0, 1.6), Vector3(0, H + 19.0, tz), black, 0.6)
	var scr := HouseProps.label_quad(b, "tv_show", 49.0, Vector3(0, H + 19.0, tz + 0.82), Vector3.ZERO)
	scr.material_override = RoomMats.screen()
	scr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the working TV (on/off, cartoons, channels, volume): living_room.tv, src/interact/objects/tv.gd
	var r: Rect2 = HouseArt.R["tv_show"]
	if Interact.build_objects():
		load(IX + "tv.gd").build(b, scr, Vector2(49.0, 49.0 * r.size.y / r.size.x * HouseArt.ASPECT), Vector3(21.5, H + 4.7, tz + 0.95))
	PropCatalog.solid(b, Vector3(30.0, 2.4, 2.6), Vector3(0, H + 1.2, D * 0.5 - 2.4), black, 1.0)
	# its glow light comes from Lighting.practicals (prop type contains "tv")


## Brick fireplace (front +Z): pillars and lintel of bricks, soot firebox with logs and glowing embers
## (light: Lighting.practicals), low hearth (step 0.7), wooden mantel (top 41.2) with a clock, candles and
## photos, chimney breast with a painting.
static func _fireplace(b: Node3D) -> void:
	var W := 56.0
	var D := 16.0
	var soot := RoomMats.soot()
	var ow := 24.0
	var oh := 22.0
	# brick surround: two pillars and a lintel around the firebox opening (library brick texture)
	var brick := RoomMats.brick()
	var px := (W * 0.5 + ow * 0.5) * 0.5
	var pw := W * 0.5 - ow * 0.5
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(pw, 40.0, D - 2.0), Vector3(s * px, 20.0, -1.0), brick, 0.4)
	PropCatalog.solid(b, Vector3(ow, 40.0 - oh, D - 2.0), Vector3(0, oh + (40.0 - oh) * 0.5, -1.0), brick, 0.4)
	PropCatalog.solid(b, Vector3(ow, oh, 3.0), Vector3(0, oh * 0.5, -D * 0.5 + 1.5), soot, 0.2)
	# firebox: soot walls, logs, embers
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(0.6, oh, D - 4.0), 0.2, soot, Vector3(s * (ow * 0.5 - 0.3), oh * 0.5, -0.5), b)
	MeshGen.rbox(Vector3(ow, 0.6, D - 4.0), 0.2, soot, Vector3(0, oh - 0.3, -0.5), b)
	var log := PropCatalog.wood(Color(0.55, 0.36, 0.24), false)
	for i in 3:
		var lg := MeshGen.rcyl(1.5, 14.0, 0.5, log, Vector3(-3.0 + i * 3.0, 2.2 + (1.6 if i == 1 else 0.0), -1.0 + i * 0.6), b, 12)
		lg.rotation = Vector3(0, 0.5 - i * 0.5, PI * 0.5)
	PropCatalog.box_col(b, Vector3(16.0, 3.6, 6.4), Vector3(0, 2.5, 0.0))   # the logs are solid: a toy climbs over them
	var ember := Mats.emissive(Color(1.0, 0.45, 0.12), 2.6)
	var fire_parent: Node3D = b
	var fire: Node3D = null
	if Interact.build_objects():
		# living_room.fireplace: put the fire out / light it (embers, flames, the firelight)
		fire = load(IX + "toggle.gd").make(b, "fireplace", "Fireplace", Vector3.ZERO, "Light the fire", "Put out the fire")
		fire.default_on = true
		fire.practical_kind = "fire"
		fire.focus = Vector3(0, 4.0, 4.0)
		fire.target_radius = 5.0
		fire.reach = 10.0
		fire.snd_on = "fire_ignite"
		fire.snd_off = "fire_out"
		fire_parent = Node3D.new()
		fire.add_child(fire_parent)
		fire.on_nodes = [fire_parent]
	for i in 7:
		var e := MeshGen.inst(MeshGen.blob(Vector3(2.6, 1.2, 2.2), 2.2, 0.0, 10), ember, Vector3(-6.0 + i * 2.0, 0.9, -2.0 + (i % 3)), fire_parent)
		e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if fire:
		for i in 4:
			var fl := MeshGen.inst(MeshGen.blob(Vector3(1.6, 4.0, 1.4), 2.0, 0.0, 10), Mats.emissive(Color(1.0, 0.6, 0.2), 2.2), Vector3(-4.5 + i * 3.0, 3.2, -1.0), fire_parent)
			fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fire.finish()
	# the firelight (flickering) comes from Lighting.practicals (prop type "fireplace")
	# hearth (low step), mantel
	PropCatalog.solid(b, Vector3(W + 8.0, 0.7, 12.0), Vector3(0, 0.35, D * 0.5 + 5.0), Mats.toy(Color(0.55, 0.56, 0.58), 0.6, "satin"), 0.25)
	PropCatalog.solid(b, Vector3(W + 6.0, 2.4, 11.0), Vector3(0, 40.0, 0.5), RoomMats.dark_wood(), 0.6)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(2.0, 3.0, 9.0), 0.4, RoomMats.dark_wood(), Vector3(s * (W * 0.5 + 1.0), 37.4, 0.5), b)
	# chimney breast above the mantel, with a painting
	PropCatalog.solid(b, Vector3(W - 8.0, 50.6, 8.0), Vector3(0, 41.2 + 25.3, -D * 0.5 + 4.0), Mats.toy(Color(0.93, 0.92, 0.86), 0.6, "matte"), 0.3)
	BathroomRoom._framed(b, "painting_hills", Vector3(0, 62.0, -D * 0.5 + 8.1), Vector3.ZERO, 28.0, Color(0.85, 0.65, 0.3))
	# mantel things: carriage clock, candles, photos
	var mt := 41.2
	var brass := RoomMats.brass()
	MeshGen.rbox(Vector3(6.0, 6.4, 3.0), 0.6, RoomMats.dark_wood(), Vector3(0, mt + 3.2, 0.0), b)
	MeshGen.inst(MeshGen.atlas_disc(2.2, ArtRegions.R["clock"]), Mats.art(0.4, true), Vector3(0, mt + 3.6, 1.55), b)
	if Interact.build_objects():
		var ck: Node3D = load(IX + "press.gd").make(b, "clock", "Clock", Vector3(0, mt + 3.6, 1.6), "use", "Wind the clock")
		ck.snd = "clock_wind"
		ck.cooldown = 1.6
		ck.target_radius = 2.4
		ck.finish()
	MeshGen.rbox(Vector3(4.0, 0.6, 1.0), 0.25, brass, Vector3(0, mt + 6.7, 0), b)
	for s in [-1.0, 1.0]:
		MeshGen.rcyl(1.2, 0.6, 0.2, brass, Vector3(s * 9.0, mt + 0.3, 0.5), b, 14)
		MeshGen.rcyl(0.8, 6.0, 0.2, Mats.toy(Color(0.98, 0.96, 0.9), 0.5, "satin"), Vector3(s * 9.0, mt + 3.6, 0.5), b, 12)
		var fl := MeshGen.inst(MeshGen.blob(Vector3(0.7, 1.6, 0.7), 2.0, 0.0, 8), Mats.emissive(Color(1.0, 0.75, 0.3), 3.0), Vector3(s * 9.0, mt + 7.4, 0.5), b)
		fl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	BathroomRoom._framed(b, "photo_1", Vector3(-20.0, mt + 4.8, -0.6), Vector3(-0.12, 0.25, 0), 5.5, Color(0.85, 0.65, 0.3))
	BathroomRoom._framed(b, "photo_2", Vector3(19.0, mt + 4.4, -0.6), Vector3(-0.12, -0.2, 0), 5.0, Color(0.25, 0.22, 0.2))


static func _bookcase(b: Node3D, rng: RandomNumberGenerator) -> void:
	var W := 50.0
	var H := 64.0
	var D := 13.0
	var wd := RoomMats.dark_wood()
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(1.8, H, D), Vector3(s * (W * 0.5 - 0.9), H * 0.5, 0), wd, 0.5)
	PropCatalog.solid(b, Vector3(W, H, 0.8), Vector3(0, H * 0.5, -D * 0.5 + 0.4), Mats.toy(Color(0.9, 0.84, 0.72), 0.6, "matte"), 0.2)
	var shelves := [0.8, 16.5, 32.5, 48.5]
	for y in shelves:
		PropCatalog.solid(b, Vector3(W - 3.0, 1.6, D), Vector3(0, y, 0), wd, 0.4)
	PropCatalog.solid(b, Vector3(W + 3.0, 2.4, D + 2.0), Vector3(0, H + 1.2, 0.5), wd, 0.8)
	MeshGen.rbox(Vector3(W - 2.0, 3.0, 1.0), 0.4, wd, Vector3(0, 1.5, D * 0.5 - 0.2), b)
	var fr := func(x: float, y: float, bw: float, bd: float) -> Transform3D:
		return Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(x, y, -D * 0.5 + 1.0 + bd))
	var book_n := 0
	for si in shelves.size():
		var shelf_y: float = shelves[si] + 0.8
		var x := -W * 0.5 + 2.2
		var gap_at := rng.randf_range(-8.0, 8.0) if si > 0 else 999.0
		var still: Array = []   # [x, width, height, depth] of the books of this shelf that are only drawn
		while x < W * 0.5 - 4.6:
			if absf(x - gap_at) < 5.0:
				# a little ornament instead of books
				if si == 1:
					HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.6, 0), Vector2(2.4, 4.0), Vector2(1.4, 7.6), Vector2(1.8, 8.4), Vector2(0, 8.4)], Mats.toy(Color(0.35, 0.6, 0.85), 0.2, "gloss"), Vector3(x + 3.0, shelf_y, 0), "shelf_vase")
				elif si == 2:
					BathroomRoom._framed(b, "photo_0", Vector3(x + 3.0, shelf_y + 4.4, -2.0), Vector3(-0.1, 0, 0), 5.5, Color(0.85, 0.65, 0.3))
				else:
					MeshGen.sphere(2.6, Mats.toy(Color(0.3, 0.55, 0.9), 0.3, "gloss"), Vector3(x + 3.0, shelf_y + 4.4, 0), b, 16)
					MeshGen.rcyl(1.4, 1.6, 0.3, wd, Vector3(x + 3.0, shelf_y + 0.8, 0), b, 12)
				x += 7.0
				gap_at = 999.0
				continue
			var bw := rng.randf_range(1.6, 2.8)
			var bh := rng.randf_range(9.0, 13.5)
			var bd := rng.randf_range(8.0, 10.0)
			var design := rng.randi() % ArtRegions.BOOK_COUNT
			# every shelf's books are real (pull them out) when objects are on (bottom shelf only on Low)
			if si == 0 or (Interact.build_objects() and Settings.quality >= 1):
				var book := PropCatalog.make_book(30.0, ArtRegions.BOOK_COLORS[design])
				book.position = Vector3(x + bw * 0.5, shelf_y + bh * 0.5 + 0.02, -D * 0.5 + 1.0 + bd * 0.5)
				var f := Transform3D(Basis(Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(0, 0, bd * 0.5))
				PropCatalog.book_mesh(book, bd, bh, bw, design, f)
				PropCatalog.box_col(book, Vector3(bw, bh, bd), Vector3.ZERO)
				book.setup_book(bd, bh, bw, f, design)
				b.add_child(book)
				# pull it out, open it, find what's hidden inside: living_room.book_<n> (src/interact/objects/book.gd)
				book_n += 1
				if Interact.build_objects():
					var bi = load(IX + "book.gd").build(book, "book_%d" % book_n)
					if book_n == 3:
						bi.default_contents = "photo"
			else:
				PropCatalog.book_mesh(b, bd, bh, bw, design, fr.call(x + bw * 0.5, shelf_y + bh * 0.5, bw, bd))
				still.append([x, bw, bh, bd])
			x += bw + 0.2
		# the books that are only drawn are solid too (a few boxes per shelf: PropCatalog.book_row_colliders)
		PropCatalog.book_row_colliders(b, still, shelf_y, -D * 0.5 + 1.0)
	# a plant trailing over the top
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(2.4, 0), Vector2(3.0, 4.0), Vector2(0, 4.0)], Mats.toy(Color(0.95, 0.94, 0.9), 0.3, "gloss"), Vector3(W * 0.5 - 7.0, H + 2.4, 0), "bookcase_pot")
	for j in 7:
		var a := TAU * float(j) / 7.0
		var lf := MeshGen.inst(MeshGen.blob(Vector3(2.0, 0.5, 1.4), 2.2, 0.0, 8), RoomMats.leaf(), Vector3(W * 0.5 - 7.0 + cos(a) * 3.2, H + 6.0 - (j % 3) * 1.6, sin(a) * 2.4 + 1.0), b)
		lf.rotation = Vector3(0.3, -a, 0.5)


## Upright piano (wall at -Z): body, walkable key ledge (top 27, z -1..17), music stand with sheet
## music, pedals, metronome.
static func _piano(b: Node3D) -> void:
	var W := 54.0
	var H := 43.0
	var black := RoomMats.piano_black()
	var brass := RoomMats.brass()
	PropCatalog.solid(b, Vector3(W, H, 10.0), Vector3(0, H * 0.5, -6.0), black, 0.8)
	PropCatalog.solid(b, Vector3(W, 23.3, 9.0), Vector3(0, 11.65, 3.5), black, 0.8)
	PropCatalog.solid(b, Vector3(W - 6.0, 3.7, 18.0), Vector3(0, 25.15, 8.0), black, 0.5)
	for s in [-1.0, 1.0]:
		PropCatalog.solid(b, Vector3(3.0, 5.0, 18.6), Vector3(s * (W * 0.5 - 1.5), 25.5, 8.0), black, 0.8)
		MeshGen.rbox(Vector3(2.4, 2.0, 2.4), 0.6, black, Vector3(s * (W * 0.5 - 2.0), 1.0, 15.0), b)
		MeshGen.rcyl(1.0, 21.0, 0.4, black, Vector3(s * (W * 0.5 - 2.0), 12.5, 15.0), b, 12)
		PropCatalog.box_col(b, Vector3(2.0, 23.0, 2.0), Vector3(s * (W * 0.5 - 2.0), 11.5, 15.0))   # the front legs are solid
	PropCatalog.solid(b, Vector3(W + 1.0, 1.2, 11.0), Vector3(0, H + 0.6, -6.0), black, 0.5)
	# keys: one white bed with dark seams, black keys
	var kw := W - 10.0
	var keys_white := Mats.toy(Color(0.98, 0.97, 0.94), 0.25, "gloss")
	var keys_black := Mats.toy(Color(0.06, 0.06, 0.07), 0.2, "gloss")
	MeshGen.rbox(Vector3(kw, 1.0, 7.0), 0.15, keys_white, Vector3(0, 27.4, 13.0), b)
	var nk := 36
	var step := kw / nk
	for i in range(1, nk):
		MeshGen.rbox(Vector3(0.12, 1.02, 6.9), 0.03, Mats.toy(Color(0.6, 0.6, 0.62), 0.5, "matte"), Vector3(-kw * 0.5 + i * step, 27.4, 13.0), b)
		if i % 7 in [1, 2, 4, 5, 6]:
			MeshGen.rbox(Vector3(step * 0.55, 1.0, 4.2), 0.12, keys_black, Vector3(-kw * 0.5 + i * step, 28.2, 11.4), b)
	MeshGen.rbox(Vector3(kw + 1.0, 1.2, 1.0), 0.3, Mats.toy(Color(0.7, 0.12, 0.14), 0.6, "matte"), Vector3(0, 27.4, 9.2), b)
	if Interact.build_objects():
		# living_room.piano_key_1..8: big keys a soldier can stomp on (C4..C5), reported as living_room.piano too
		for i in 8:
			var k: Node3D = load(IX + "press.gd").make(b, "piano_key_%d" % (i + 1), "Piano", Vector3(-8.0 + i * 4.0, 27.9, 13.0), "press", "Play a note")
			k.snd = "piano_%d" % (i + 1)
			k.relay_id = "piano"
			k.physical = true
			k.walk_press = true
			k.cooldown = 0.18
			k.target_radius = 1.6
			k.reach = 6.0
			k.priority = 0.2
			k.cap = Node3D.new()
			k.add_child(k.cap)
			InteractFx.box(Vector3(3.6, 0.35, 6.4), 0.12, keys_white, Vector3(0, 0.15, 0), k.cap)
			InteractFx.box(Vector3(3.4, 0.08, 0.5), 0.03, Mats.toy(Color(0.9, 0.3, 0.3) if i == 0 else Color(0.6, 0.6, 0.62), 0.4, "gloss"), Vector3(0, 0.36, 2.9), k.cap)
			k.dip = Vector3(0, -0.3, 0)
			k.turn = Vector3(0.05, 0, 0)
			k.finish()
	# music stand with sheet music, brass badge, candle sconces
	var stand := MeshGen.rbox(Vector3(W * 0.55, 9.0, 0.6), 0.3, black, Vector3(0, 32.5, -0.4), b)
	stand.rotation.x = -0.2
	PropCatalog.box_col(b, Vector3(W * 0.55, 9.0, 0.8), Vector3(0, 32.5, -0.4), Vector3(-0.2, 0, 0))   # the music stand is solid
	var sheet := HouseProps.label_quad(b, "sheet_music", 13.0, Vector3(-6.5, 33.0, 0.05), Vector3(-0.2, 0.04, 0), 0.7, false)
	sheet.position.z = 0.0
	HouseProps.label_quad(b, "sheet_music", 13.0, Vector3(6.6, 32.9, 0.05), Vector3(-0.2, -0.04, 0), 0.7, false)
	MeshGen.inst(MeshGen.text_mesh("MELODIA", 1.4, 0.12), brass, Vector3(0, 29.8, -0.95), b)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.6, 0.6, 1.4), 0.25, brass, Vector3(s * 10.0, 3.0, 8.4), b)
	MeshGen.rbox(Vector3(1.6, 0.6, 1.4), 0.25, brass, Vector3(0, 3.0, 8.4), b)
	# metronome and a framed photo on top
	var met := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(-2.4, 0), Vector2(2.4, 0), Vector2(0.9, 8.0), Vector2(-0.9, 8.0)]), 3.0, 0.3, "metronome"), RoomMats.dark_wood(), Vector3(14.0, H + 1.2, -5.0), b)
	met.rotation.y = -0.3
	var arm := MeshGen.rcyl(0.15, 6.0, 0.05, brass, Vector3(14.2, H + 5.2, -3.4), b, 6)
	arm.rotation = Vector3(0, -0.3, 0.3)
	BathroomRoom._framed(b, "photo_1", Vector3(-12.0, H + 5.2, -6.0), Vector3(-0.1, 0.2, 0), 7.0, Color(0.85, 0.65, 0.3))


static func _piano_bench(b: Node3D) -> void:
	var W := 30.0
	var D := 11.0
	var H := 17.0
	var black := RoomMats.piano_black()
	if Interact.build_objects():
		# living_room.piano_bench: the -X end of the seat lifts on its back hinge onto a storage box
		# (container: the letter); the rest of the seat is fixed, so the songbook ramp lying on it stays put
		var LW := 10.0
		var lx := -W * 0.5 + LW * 0.5
		var fw := W - LW
		var fx := W * 0.5 - fw * 0.5
		PropCatalog.solid(b, Vector3(W - 2.0, 4.0, D - 1.0), Vector3(0, H - 5.0, 0), black, 0.4)
		MeshGen.rbox(Vector3(LW - 3.0, 0.3, D - 3.0), 0.1, Mats.toy(Color(0.5, 0.12, 0.14), 0.6, "matte"), Vector3(lx + 0.5, H - 2.9, 0), b)
		PropCatalog.solid(b, Vector3(fw - 0.2, 3.0, D), Vector3(fx + 0.1, H - 1.5, 0), black, 0.6)
		MeshGen.inst(MeshGen.blob(Vector3(fw - 1.2, 1.6, D - 1.0), 4.0, 0.3, 18), Mats.toy(Color(0.5, 0.12, 0.14), 0.5, "satin"), Vector3(fx + 0.1, H + 0.4, 0), b)
		PropCatalog.box_col(b, Vector3(fw, 1.2, D), Vector3(fx, H + 0.6, 0))
		var piv := Vector3(lx, H - 3.0, -D * 0.5)
		var h: Node3D = load(IX + "hinge.gd").make(b, "piano_bench", "Piano bench", piv, Vector3.RIGHT, -1.9, {"open": "Lift the seat", "close": "Close the seat"})
		h.snd_open = "chest_open"
		h.snd_close = "chest_close"
		h.container = true
		PropCatalog.mesh(h.leaf, MeshGen.rounded_box(Vector3(LW - 0.2, 3.0, D), 0.6), black, Vector3(0, 1.5, D * 0.5))
		MeshGen.inst(MeshGen.blob(Vector3(LW - 1.2, 1.6, D - 1.0), 3.0, 0.3, 18), Mats.toy(Color(0.5, 0.12, 0.14), 0.5, "satin"), Vector3(0, 3.4, D * 0.5), h.leaf)
		h.grab = Vector3(0, 1.5, D)
		h.target_radius = 3.0
		h.item_anchor = Node3D.new()
		h.item_anchor.position = Vector3(lx + 0.5, H - 2.7, 0)
		b.add_child(h.item_anchor)
		h.finish([[Vector3(LW, 3.0, D), Vector3(0, 1.5, D * 0.5)], [Vector3(LW, 1.2, D), Vector3(0, 3.6, D * 0.5)]])
	else:
		PropCatalog.solid(b, Vector3(W, 3.0, D), Vector3(0, H - 1.5, 0), black, 0.6)
		MeshGen.inst(MeshGen.blob(Vector3(W - 1.0, 1.6, D - 1.0), 4.0, 0.3, 18), Mats.toy(Color(0.5, 0.12, 0.14), 0.5, "satin"), Vector3(0, H + 0.4, 0), b)
	for x in [-1.0, 1.0]:
		for z in [-1.0, 1.0]:
			var p := Vector3(x * (W * 0.5 - 2.0), 0, z * (D * 0.5 - 1.8))
			HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.0, 0), Vector2(0.8, 7.0), Vector2(1.2, 9.0), Vector2(1.1, H - 3.0), Vector2(0, H - 3.0)], black, p, "bench_leg", 12)
			PropCatalog.box_col(b, Vector3(2.2, H - 3.0, 2.2), p + Vector3(0, (H - 3.0) * 0.5, 0))
	if not Interact.build_objects():
		PropCatalog.box_col(b, Vector3(W, 1.2, D), Vector3(0, H + 0.6, 0))


## Floor lamp with a fabric shade (the light itself: Lighting.practicals).
static func _floor_lamp(b: Node3D) -> void:
	var brass := RoomMats.brass()
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.4, 0), Vector2(4.5, 0.4), Vector2(3.4, 1.2), Vector2(0.8, 1.6), Vector2(0, 1.6)], brass, Vector3.ZERO, "flamp_base", 24)
	MeshGen.rcyl(0.45, 52.0, 0.15, brass, Vector3(0, 27.0, 0), b, 10)
	var shade := RoomMats.lamp_shade()
	var prof := [Vector2(6.4, 0), Vector2(4.0, 9.0)]
	HouseProps.lathe(b, prof, shade, Vector3(0, 52.0, 0), "flamp_shade_o", 28)
	HouseProps.lathe(b, [Vector2(3.85, 9.0), Vector2(6.25, 0)], shade, Vector3(0, 52.0, 0), "flamp_shade_i", 28)
	var bulb := MeshGen.sphere(1.6, Mats.emissive(Color(1.0, 0.9, 0.7), 3.0), Vector3(0, 55.0, 0), b, 12)
	bulb.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	PropCatalog.cyl_collider(b, 4.4, 1.6, Vector3(0, 0.8, 0))
	PropCatalog.box_col(b, Vector3(1.2, 52.0, 1.2), Vector3(0, 27.0, 0))
	PropCatalog.cyl_collider(b, 5.2, 9.0, Vector3(0, 56.5, 0))   # the shade (planes fly up there)
	# its light comes from Lighting.practicals (prop type "floor_lamp"), scaled by the time of day
	if Interact.build_objects():
		# living_room.lamp: a foot switch on the base turns the bulb and the room's lamp light on and off
		bulb.free()
		var t: Node3D = load(IX + "toggle.gd").make(b, "lamp", "Lamp", Vector3.ZERO, "Turn on the lamp", "Turn off the lamp")
		t.default_on = true
		t.practical_kind = "lamp"
		var bl := MeshGen.sphere(1.6, Mats.emissive(Color(1.0, 0.9, 0.7), 3.0), Vector3(0, 55.0, 0), t, 12)
		bl.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.on_nodes = [bl]
		t.focus = Vector3(3.0, 1.4, 1.5)
		t.target_radius = 1.6
		t.knob = Node3D.new()
		t.knob.position = Vector3(3.0, 1.4, 1.5)
		t.add_child(t.knob)
		MeshGen.rcyl(1.0, 0.6, 0.2, Mats.toy(Color(0.15, 0.15, 0.17), 0.4, "gloss"), Vector3.ZERO, t.knob, 14)
		t.knob_dip = Vector3(0, -0.3, 0)
		t.finish()


## Potted monstera: ceramic pot, stems and big split leaves.
static func _big_plant(b: Node3D) -> void:
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(4.6, 0), Vector2(5.4, 1.0), Vector2(6.2, 11.0), Vector2(6.6, 11.4), Vector2(6.4, 12.2), Vector2(5.8, 12.0), Vector2(0, 11.6)], Mats.toy(Color(0.95, 0.93, 0.88), 0.3, "gloss"), Vector3.ZERO, "bigplant_pot", 28)
	MeshGen.torus(5.7, 6.5, Mats.toy(Color(0.3, 0.6, 0.62), 0.3, "gloss"), Vector3(0, 8.0, 0), b)
	MeshGen.rcyl(5.6, 0.4, 0.1, Mats.toy(Color(0.32, 0.22, 0.15), 0.95, "matte"), Vector3(0, 11.6, 0), b, 24)
	PropCatalog.cyl_collider(b, 6.2, 12.0, Vector3(0, 6.0, 0))
	var stem := Mats.toy(Color(0.32, 0.55, 0.28), 0.6, "satin")
	var leaf := RoomMats.leaf()
	var leaf_poly := PackedVector2Array()
	for i in 24:
		var t := TAU * float(i) / 24.0
		var r := 1.0 - 0.18 * absf(sin(t * 3.0)) * (1.0 if sin(t) < 0.4 else 0.0)
		leaf_poly.append(Vector2(sin(t) * 5.0 * r, (cos(t) * 0.5 + 0.5) * 11.0 * r * (1.0 - 0.15 * cos(t))))
	var lm := MeshGen.extrude(leaf_poly, 0.3, 0.1, "monstera_leaf")
	for k in 8:
		var a := TAU * float(k) / 8.0 + 0.3
		var hgt := 22.0 + (k % 3) * 6.0
		var tip := Vector3(cos(a) * 9.0, hgt, sin(a) * 9.0)
		var pts := PackedVector3Array([Vector3(cos(a) * 1.0, 11.6, sin(a) * 1.0), Vector3(cos(a) * 3.0, hgt * 0.6, sin(a) * 3.0), tip])
		MeshGen.inst(MeshGen.tube(pts, 0.35, 5), stem, Vector3.ZERO, b)
		var lf := MeshGen.inst(lm, leaf, tip, b)
		lf.basis = Basis(Vector3.UP, -a + PI * 0.5) * Basis(Vector3.RIGHT, -0.9 - (k % 2) * 0.3)


static func _radiator(b: Node3D, params: Dictionary) -> void:
	var W: float = params.get("width", 40.0)
	var white := Mats.toy(Color(0.97, 0.97, 0.95), 0.35, "satin")
	var n := int(W / 2.2)
	for i in n:
		MeshGen.rbox(Vector3(1.6, 19.0, 4.0), 0.6, white, Vector3(-W * 0.5 + 1.1 + i * 2.2, 12.5, 0), b)
	for y in [3.6, 21.6]:
		MeshGen.rbox(Vector3(W, 1.4, 2.4), 0.5, white, Vector3(0, y, 0), b)
	for s in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(1.4, 3.0, 2.0), 0.3, white, Vector3(s * (W * 0.5 - 3.0), 1.5, -0.6), b)
	MeshGen.rcyl(0.9, 2.4, 0.3, RoomMats.chrome(), Vector3(W * 0.5 + 0.8, 4.0, 0), b, 12)
	PropCatalog.box_col(b, Vector3(W, 22.4, 4.0), Vector3(0, 11.2, 0))


static func _big_rug(b: Node3D, params: Dictionary) -> void:
	var s: Array = params.get("size", [120, 84])
	var w := float(s[0])
	var d := float(s[1])
	var h := 0.3
	MeshGen.rbox(Vector3(w, h, d), h * 0.5, RoomMats.living_rug(Vector2(w, d)), Vector3(0, h * 0.5, 0), b)
	var fringe := Mats.toy(Color(0.96, 0.92, 0.82), 0.8, "matte")
	for side in [-1.0, 1.0]:
		MeshGen.rbox(Vector3(w - 1.0, 0.15, 2.2), 0.06, fringe, Vector3(0, 0.08, side * (d * 0.5 + 1.0)), b)
	var bev := 1.2
	var cs := CollisionShape3D.new()
	var sh := ConvexPolygonShape3D.new()
	sh.points = PackedVector3Array([
		Vector3(-w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, -d * 0.5), Vector3(w * 0.5, 0, d * 0.5), Vector3(-w * 0.5, 0, d * 0.5),
		Vector3(-w * 0.5 + bev, h, -d * 0.5 + bev), Vector3(w * 0.5 - bev, h, -d * 0.5 + bev),
		Vector3(w * 0.5 - bev, h, d * 0.5 - bev), Vector3(-w * 0.5 + bev, h, d * 0.5 - bev),
	])
	cs.shape = sh
	b.add_child(cs)


# --- movable living-room things -----------------------------------------------------------------------

static func _cushion(b: Node3D, c: Color) -> void:
	MeshGen.inst(MeshGen.blob(Vector3(11.0, 3.8, 11.0), 3.2, 0.5, 18), RoomMats.cushion(c), Vector3(0, 1.9, 0), b)
	MeshGen.sphere(0.45, Mats.toy(c.darkened(0.25), 0.4, "satin"), Vector3(0, 3.2, 0), b, 8)
	PropCatalog.box_col(b, Vector3(10.0, 3.2, 10.0), Vector3(0, 1.6, 0))


## Board-game box (Space Snakes / Ladder Race / Dino Dash): printed lid and sides.
static func _game_box(b: Node3D, kind: int) -> void:
	var sz := Vector3(20.0, 3.4, 14.0)
	var k := kind % 3
	var side: Rect2 = HouseArt.R["game_side_%d" % k]
	var top: Rect2 = HouseArt.R["game_%d" % k]
	HouseProps.label_box(b, sz, [side, side, top, HouseArt.R["game_bottom"], side, side], Vector3(0, sz.y * 0.5, 0), 0.25, 0.45)
	PropCatalog.box_col(b, sz, Vector3(0, sz.y * 0.5, 0))
	if b is PhysicsProp:
		(b as PhysicsProp).debris_color = [Color(0.2, 0.3, 0.7), Color(0.9, 0.4, 0.3), Color(0.35, 0.7, 0.35)][k]


static func _game_stack(b: Node3D, params: Dictionary, rng: RandomNumberGenerator) -> void:
	var n := int(params.get("count", 3))
	for i in n:
		var g := PropCatalog.make_prop("wood_hollow", 50.0, Color(0.3, 0.55, 0.9))
		g.position = Vector3(rng.randf_range(-0.8, 0.8), i * 3.42 + 0.01, rng.randf_range(-0.6, 0.6))
		g.rotation.y = rng.randf_range(-0.2, 0.2) + (PI if i % 2 == 1 else 0.0)
		_game_box(g, (i + int(params.get("kind", 0))) % 3)
		b.add_child(g)


const BRICK_COLORS := [Color(0.92, 0.22, 0.2), Color(0.2, 0.48, 0.95), Color(1.0, 0.8, 0.12), Color(0.25, 0.72, 0.32), Color(0.97, 0.97, 0.95), Color(1.0, 0.55, 0.12)]


## Big building brick, 2 x 4 studs (8 x 3.4 x 4).
static func _brick(b: Node3D, ci: int) -> void:
	var m := Mats.toy(BRICK_COLORS[ci % BRICK_COLORS.size()], 0.2, "gloss")
	PropCatalog.solid(b, Vector3(8.0, 3.4, 4.0), Vector3(0, 1.7, 0), m, 0.25)
	for x in [-3.0, -1.0, 1.0, 3.0]:
		for z in [-1.0, 1.0]:
			MeshGen.rcyl(0.68, 0.9, 0.15, m, Vector3(x, 3.75, z), b, 12)


static func _brick_tower(b: Node3D, params: Dictionary) -> void:
	var levels := int(params.get("levels", 5))
	var ci := 0
	for lv in levels:
		var cross := lv % 2 == 1
		for i in 2:
			var br := PropCatalog.make_prop("plastic", 70.0, BRICK_COLORS[ci % 6])
			var o := (float(i) - 0.5) * 4.0
			br.position = Vector3(0 if cross else 0, lv * 3.42 + 0.01, 0) + (Vector3(o, 0, 0) if cross else Vector3(0, 0, o))
			br.rotation.y = PI * 0.5 if cross else 0.0
			_brick(br, ci % 6)
			b.add_child(br)
			ci += 1


## TV remote (the -Z end points at the TV): big buttons a trooper can jump on (living_room.remote_*:
## power, channel up / down, volume; src/interact/objects/remote.gd), a number pad, an IR window.
static func _remote(b: Node3D) -> void:
	var black := Mats.toy(Color(0.14, 0.14, 0.16), 0.35, "gloss")
	PropCatalog.solid(b, Vector3(3.0, 1.0, 8.4), Vector3(0, 0.5, 0), black, 0.45)
	MeshGen.rbox(Vector3(1.4, 0.5, 0.2), 0.1, Mats.toy(Color(0.35, 0.1, 0.12), 0.1, "gloss"), Vector3(0, 0.55, -4.2), b)
	for i in 6:
		MeshGen.rbox(Vector3(0.62, 0.16, 0.5), 0.08, Mats.toy(Color(0.7, 0.72, 0.75), 0.4, "gloss"), Vector3(-0.75 + (i % 3) * 0.75, 1.02, 1.9 + (i / 3) * 0.85), b)
	if not Interact.build_objects():
		# still buttons (objects off)
		MeshGen.rcyl(0.5, 0.3, 0.1, Mats.toy(Color(0.92, 0.2, 0.2), 0.3, "gloss"), Vector3(0.7, 1.15, -3.2), b, 16)
		for z in [-1.5, -0.4]:
			MeshGen.rbox(Vector3(1.05, 0.28, 0.9), 0.12, Mats.toy(Color(0.3, 0.75, 0.35), 0.3, "gloss"), Vector3(-0.65, 1.14, z), b)
		MeshGen.rbox(Vector3(1.05, 0.28, 2.0), 0.12, Mats.toy(Color(0.25, 0.5, 0.95), 0.3, "gloss"), Vector3(0.7, 1.14, -0.95), b)
		return
	load(IX + "remote.gd").build(b, "power", Vector3(0.7, 1.0, -3.2), Vector3(1.0, 0.3, 1.0), Color(0.92, 0.2, 0.2), true)
	load(IX + "remote.gd").build(b, "ch_up", Vector3(-0.65, 1.0, -1.5), Vector3(1.05, 0.28, 0.9), Color(0.3, 0.75, 0.35))
	load(IX + "remote.gd").build(b, "ch_down", Vector3(-0.65, 1.0, -0.4), Vector3(1.05, 0.28, 0.9), Color(0.3, 0.75, 0.35))
	load(IX + "remote.gd").build(b, "vol", Vector3(0.7, 1.0, -0.95), Vector3(1.05, 0.28, 2.0), Color(0.25, 0.5, 0.95))


static func _vase(b: Node3D) -> void:
	HouseProps.lathe(b, [Vector2(0, 0), Vector2(1.6, 0), Vector2(2.6, 3.0), Vector2(1.2, 7.0), Vector2(1.5, 8.0), Vector2(0, 8.0)], Mats.toy(Color(0.3, 0.55, 0.85), 0.2, "gloss"), Vector3.ZERO, "flower_vase", 20)
	var cols := [Color(1.0, 0.45, 0.6), Color(1.0, 0.85, 0.25), Color(0.95, 0.95, 1.0)]
	for i in 3:
		var a := TAU * float(i) / 3.0
		var tip := Vector3(cos(a) * 2.0, 13.0 + i, sin(a) * 2.0)
		MeshGen.inst(MeshGen.tube(PackedVector3Array([Vector3(0, 7.0, 0), Vector3(cos(a) * 0.8, 10.0, sin(a) * 0.8), tip]), 0.15, 4), Mats.toy(Color(0.3, 0.6, 0.3), 0.6, "satin"), Vector3.ZERO, b)
		for p in 5:
			var pa := TAU * float(p) / 5.0
			MeshGen.sphere(0.65, Mats.toy(cols[i], 0.4, "gloss"), tip + Vector3(cos(pa) * 0.7, 0, sin(pa) * 0.7), b, 8)
		MeshGen.sphere(0.45, Mats.toy(Color(1.0, 0.8, 0.2), 0.4, "gloss"), tip + Vector3(0, 0.3, 0), b, 8)
	PropCatalog.cyl_collider(b, 2.2, 8.0, Vector3(0, 4.0, 0))
